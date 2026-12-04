//! SQLite schema（v3）初始化与迁移。
//!
//! 建表脚本与 Dart 侧 `lib/database/schema.dart` 逐字一致，版本号与
//! `lib/database/app_database.dart` 的 `currentSchemaVersion` 对齐：App 与
//! breeze-server 可能读写同一个数据库文件，建表结果必须相同。
//!
//! 迁移策略也与 Dart 侧一致：`PRAGMA user_version` 为 0 时整体建表；否则按
//! 版本顺序补齐，每一步自己推进 `user_version`。

use anyhow::{Context, Result, bail};

use crate::db::sql;

/// 当前 schema 版本。
pub const CURRENT_SCHEMA_VERSION: i64 = 3;

/// 初始建表脚本（已包含到 v3 的全部表与索引）。
pub const DATABASE_SCHEMA_SQL: &str = include_str!("schema_v3.sql");

const MIGRATE_TO_V2_SQL: &str = r#"
ALTER TABLE "PluginScript" ADD COLUMN "scriptUpdatedAt" INTEGER NOT NULL DEFAULT 0;
UPDATE "PluginScript" SET "scriptUpdatedAt" = COALESCE(
  (SELECT "updatedAt" FROM "PluginInfo" WHERE "PluginInfo"."uuid" = "PluginScript"."uuid"),
  0
) WHERE "scriptUpdatedAt" = 0;
PRAGMA user_version = 2;
"#;

const MIGRATE_TO_V3_SQL: &str = r#"ALTER TABLE "ComicFolder" ADD COLUMN "coverComicUniqueKey" TEXT;
PRAGMA user_version = 3;
"#;

/// 读取 `PRAGMA user_version`。
pub fn read_user_version(handle: i64) -> Result<i64> {
    let db = sql::get(handle)?;
    let raw = db
        .query_json("PRAGMA user_version", "[]")
        .context("query PRAGMA user_version")?;
    let rows: serde_json::Value =
        serde_json::from_str(&raw).context("parse PRAGMA user_version result")?;
    Ok(rows
        .as_array()
        .and_then(|rows| rows.first())
        .and_then(|row| row.get("user_version"))
        .and_then(serde_json::Value::as_i64)
        .unwrap_or(0))
}

/// 建表 + 迁移到 [`CURRENT_SCHEMA_VERSION`]。
///
/// 数据库版本高于当前代码时直接报错，避免新版本写的库被旧代码静默改坏
/// （与 Dart 侧 `DatabaseIncompatibleException` 对应）。
pub fn ensure_schema(handle: i64) -> Result<()> {
    let version = read_user_version(handle)?;
    if version > CURRENT_SCHEMA_VERSION {
        bail!("SQLite schema v{version} is newer than supported v{CURRENT_SCHEMA_VERSION}");
    }
    let db = sql::get(handle)?;
    if version == 0 {
        db.execute_script(DATABASE_SCHEMA_SQL)
            .context("create SQLite schema")?;
        return Ok(());
    }
    if version < 2 {
        db.execute_script(MIGRATE_TO_V2_SQL)
            .context("migrate SQLite schema to v2")?;
    }
    if version < 3 {
        // v2 → v3 可能已经手工加过该列（部分中间版本写过），先探测再决定。
        let columns = db
            .query_json(r#"PRAGMA table_info("ComicFolder")"#, "[]")
            .context("query ComicFolder columns")?;
        let has_cover_column = serde_json::from_str::<serde_json::Value>(&columns)
            .ok()
            .and_then(|rows| {
                rows.as_array().map(|rows| {
                    rows.iter().any(|row| {
                        row.get("name").and_then(|v| v.as_str()) == Some("coverComicUniqueKey")
                    })
                })
            })
            .unwrap_or(false);
        let script = if has_cover_column {
            "PRAGMA user_version = 3;\n"
        } else {
            MIGRATE_TO_V3_SQL
        };
        db.execute_script(script)
            .context("migrate SQLite schema to v3")?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn schema_sql_marks_version_three() {
        assert!(DATABASE_SCHEMA_SQL.contains("PRAGMA user_version = 3;"));
        assert!(DATABASE_SCHEMA_SQL.contains(r#"CREATE TABLE IF NOT EXISTS "PluginScript""#));
        assert!(CURRENT_SCHEMA_VERSION == 3);
    }
}
