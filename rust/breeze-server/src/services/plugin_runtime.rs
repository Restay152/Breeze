//! 插件运行时服务：按需安装 bundle、跑 `init`、转发调用与图片拉取。
//!
//! 每次调用前都确认「runtime 里装的 bundle 与库里的 script revision 一致」，
//! 插件升级 / 重新安装后旧 runtime 会被自动替换，不会出现「脚本换了但还在跑
//! 旧代码」的情况。

use std::collections::HashMap;

use anyhow::{Context, Result, bail};
use breeze_core::qjs::{self, QjsRuntimeBuilder};
use serde_json::{Value, json};
use tokio::sync::Mutex;

use crate::db::Db;
use crate::db::plugins;

/// 一次图片拉取的结果。
#[derive(Clone, Debug)]
pub struct FetchedImage {
    pub bytes: Vec<u8>,
    pub status_code: Option<u16>,
}

/// 已安装 runtime 的状态。
#[derive(Clone, Debug)]
struct RuntimeState {
    revision: String,
    init_done: bool,
}

/// 插件运行时服务。
#[derive(Debug)]
pub struct PluginService {
    db: Db,
    runtimes: Mutex<HashMap<String, RuntimeState>>,
}

impl PluginService {
    pub fn new(db: Db) -> Self {
        Self {
            db,
            runtimes: Mutex::new(HashMap::new()),
        }
    }

    pub fn db(&self) -> &Db {
        &self.db
    }

    /// 确认 runtime 已加载当前脚本并跑过 `init`。
    ///
    /// 返回本次使用的 script revision，便于调用方在日志里对齐。
    pub async fn ensure_ready(&self, uuid: &str, runtime_name: &str) -> Result<String> {
        let info =
            plugins::get(&self.db, uuid)?.with_context(|| format!("unknown plugin {uuid}"))?;
        if info.is_deleted {
            bail!("plugin {uuid} is deleted");
        }
        let script = plugins::script_source(&self.db, uuid)?.unwrap_or_default();
        if script.trim().is_empty() {
            bail!("plugin {uuid} has no script");
        }
        let revision = if info.script_revision.is_empty() {
            plugins::script_revision(&script)
        } else {
            info.script_revision.clone()
        };

        // 快路径：已有 runtime 且 revision 一致。
        if self
            .runtimes
            .lock()
            .await
            .get(runtime_name)
            .is_some_and(|state| state.revision == revision && state.init_done)
        {
            return Ok(revision);
        }

        // 安装（同一把锁串行化，避免并发首调重复编译同一份 bundle）。
        let mut runtimes = self.runtimes.lock().await;
        if runtimes
            .get(runtime_name)
            .is_some_and(|state| state.revision == revision && state.init_done)
        {
            return Ok(revision);
        }
        QjsRuntimeBuilder::new(runtime_name)
            .filesystem(false)
            .bundle(uuid, script)
            .build()
            .await
            .with_context(|| format!("failed to install bundle for plugin {uuid}"))?;
        runtimes.insert(
            runtime_name.to_string(),
            RuntimeState {
                revision: revision.clone(),
                init_done: false,
            },
        );
        drop(runtimes);

        // `init` 只等跑完：插件没导出 init 视为成功（与 Dart 侧语义一致）。
        match qjs::qjs_task_call(
            runtime_name.to_string(),
            String::new(),
            false,
            None,
            None,
            "init".to_string(),
            "{}".to_string(),
        )
        .await
        {
            Ok(_) => {}
            Err(error) if is_missing_function(&error) => {
                tracing::debug!("plugin {uuid} has no init(): {error}");
            }
            Err(error) => {
                return Err(error).context("plugin init failed");
            }
        }

        if let Some(state) = self.runtimes.lock().await.get_mut(runtime_name) {
            state.init_done = true;
        }
        Ok(revision)
    }

    /// 调用插件函数，返回原始字节（JSON 或二进制）。
    pub async fn call(
        &self,
        uuid: &str,
        runtime_name: &str,
        fn_path: &str,
        args: &Value,
        task_group: &str,
    ) -> Result<Vec<u8>> {
        self.ensure_ready(uuid, runtime_name).await?;
        qjs::qjs_task_call(
            runtime_name.to_string(),
            task_group.to_string(),
            false,
            None,
            None,
            fn_path.to_string(),
            args.to_string(),
        )
        .await
        .with_context(|| format!("plugin {uuid} call {fn_path} failed"))
    }

    /// 调用插件函数并把返回值当 JSON 解析。
    pub async fn call_json(
        &self,
        uuid: &str,
        runtime_name: &str,
        fn_path: &str,
        args: &Value,
        task_group: &str,
    ) -> Result<Value> {
        let bytes = self
            .call(uuid, runtime_name, fn_path, args, task_group)
            .await?;
        let text = String::from_utf8_lossy(&bytes);
        let value: Value = serde_json::from_str(&text)
            .with_context(|| format!("plugin {uuid} {fn_path} did not return JSON: {text}"))?;
        Ok(value)
    }

    /// 通过插件拉取一张图片。
    ///
    /// `deobfuscate = true` 时结果会先过禁漫反混淆再返回。
    pub async fn fetch_image(
        &self,
        uuid: &str,
        runtime_name: &str,
        url: &str,
        timeout_ms: u64,
        deobfuscate: bool,
        task_group: &str,
    ) -> Result<FetchedImage> {
        self.ensure_ready(uuid, runtime_name).await?;
        let args = json!({
            "url": url,
            "timeoutMs": timeout_ms,
            "extern": {},
        });
        let raw = qjs::qjs_fetch_image(
            runtime_name.to_string(),
            task_group.to_string(),
            false,
            None,
            None,
            "fetchImageBytes".to_string(),
            args.to_string(),
        )
        .await
        .with_context(|| format!("plugin {uuid} fetchImageBytes failed for {url}"))?;

        let result = qjs::decode_fetch_image_result(&raw)
            .with_context(|| format!("failed to decode fetchImageBytes result for {url}"))?;
        if let Some(error) = result.error {
            bail!("fetchImageBytes error for {url}: {error}");
        }
        let bytes = if deobfuscate && !result.bytes.is_empty() {
            breeze_core::decode::deobfuscate_image_bytes(result.bytes, 0, url)
                .with_context(|| format!("failed to deobfuscate image {url}"))?
        } else {
            result.bytes
        };
        Ok(FetchedImage {
            bytes,
            status_code: result.status_code,
        })
    }

    /// 释放 runtime（插件被删除 / 升级时使用）。
    pub async fn drop_runtime(&self, runtime_name: &str) {
        self.runtimes.lock().await.remove(runtime_name);
        if let Err(error) = qjs::qjs_drop_runtime(runtime_name.to_string()).await {
            tracing::debug!("drop qjs runtime {runtime_name} failed: {error}");
        }
    }

    /// 插件的 `getInfo` 内容（`getInfoJson` 解析结果）。
    pub fn plugin_info(&self, uuid: &str) -> Result<Value> {
        Ok(plugins::get(&self.db, uuid)?
            .map(|info| info.info)
            .unwrap_or(Value::Null))
    }
}

fn is_missing_function(error: &anyhow::Error) -> bool {
    let text = error.to_string().to_lowercase();
    text.contains("is not a function") || text.contains("not a function")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn missing_function_detection() {
        let error = anyhow::anyhow!("TypeError: init is not a function");
        assert!(is_missing_function(&error));
        assert!(!is_missing_function(&anyhow::anyhow!("network down")));
    }
}
