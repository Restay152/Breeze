# Breeze 搜图个人版

这是 `Restay152/Breeze` 的 Android 个人功能，基于上游 v3.1.3。搜图服务来自 [soutubot.moe](https://soutubot.moe/)，图片直接由手机上传到该网站，无需电脑或 Telegram 机器人持续在线。

## 使用

1. 安装个人版 ARM64 APK，应用名为「Breeze 搜图个人版」，包名 `com.zephyr.breeze.soutu`，可以与官方版共存。
2. 在「发现」点击图片搜索图标选择图片，或者在 Telegram、系统相册中将**一张图片**分享给个人版。选图后自动搜索，不需要引用消息或发送命令。
3. 支持 JPEG、PNG、WebP。分享文件上限 25 MiB、4000 万像素；上传前会在需要时压缩到宽度不超过 2000、文件不超过 5 MiB。服务端处理开关控制网站处理，不影响必要的本地压缩。
4. 结果中的「打开详情」支持 NHentai、禁漫、E-Hentai，进入详情后使用 Breeze 原有阅读器。首次使用需在插件管理中安装并启用相应图源，按其要求登录或填写 API 配置；搜图不会代办图源认证。
5. 无可靠作品 ID 或缺少 E-Hentai token 时只保留网页入口。低相似度提示不代表准确命中，需核对作品标题与封面。

取消会停止本地等待和后续查询，网站已经接收的任务可能继续执行。断网或超时后「重试 / 查询原任务」先查询相同任务，只有服务器明确返回不存在才重新上传。更改匹配选项后重试会创建新任务。多图分享会提示重新选择单图。

## 维护分支

- `upstream`：官方 `breeze-project-org/Breeze`。
- `origin`：个人 `Restay152/Breeze`。
- `main`：纯上游，不存放个人功能。
- `personal/soutu`：默认开发分支，保留个人功能。
- `personal/sync-vX.Y.Z`：每日检查上游稳定 Release 后创建的同步 PR；不会自动合并或发布。

每日工作流按香港时间 09:15 检查（GitHub 定时任务可能延后）。有冲突时 PR 会列出冲突文件；需解决后重新运行 CI。没有冲突时显式派发个人 CI，因为 `GITHUB_TOKEN` 创建的 PR 不会自动触发新的 `pull_request` 工作流。上游新增的工作流也应在 Fork 中检查并停用不需要的流程。

手动更新：

在 Codex 中可选择「Breeze 更新并审查合并」技能，或发送：

```text
$breeze-sync-review
```

该手动入口默认同步上游最新稳定版：隔离合并与处理冲突 → 代码审查 → 验证当前候选提交的 CI → 直接合入 `personal/soutu` → 跟踪个人 ARM64 APK 构建。一次调用授权完成本轮合并，不再额外等待点击合并；发布 Release 单独触发。用户也可在同一条指令中指定目标版本或只审查。

技能维护在 `.agents/skills/breeze-sync-review/`。从其他电脑克隆后，在 Codex 中打开 Breeze 仓库即可从项目技能发现它。现有每日检查、创建 PR 的计划继续保留。

不通过 Codex 时，也可直接用 Git：

```powershell
git switch personal/soutu
git fetch upstream --tags
git merge vX.Y.Z
# 解决冲突、验证，再提交并 push；不使用 reset --hard 覆盖个人功能。
```

## 构建与发布

插件源文件位于 `personal/plugins/soutubot/src/index.ts`。生成的 `asset/plugins/soutubot.bundle.cjs` 不提交仓库，由构建步骤产生。修改插件代码后同步提升插件版本及 `lib/plugin/personal_image_search_plugin.dart` 中的安装版本，才能更新已安装脚本。

```powershell
cd personal/plugins/soutubot
npm ci
npm test
cd ../../..
flutter pub get
dart ./script/codegen/code_generate.dart
flutter test test/page/image_search test/service/personal_update_test.dart
```

工具版本以 `.fvmrc`、`rust/rust-toolchain.toml`、`android/app/build.gradle.kts` 为准。还需 LLVM/Clang、对应系统的 C/C++ 工具链、Java 21、Android SDK/NDK。Windows 上只有 Rust 而没有 MSVC 时，原生资产测试和完整代码生成无法完成。

GitHub Actions 的 `Personal Android` 会构建插件、运行统一代码生成、静态检查与任务测试，构建 ARM64 APK。普通 push 仅上传构建产物；在 `personal/soutu` 手动运行并勾选 `publish`，通过检查后才创建个人 Release。PR 和同步分支运行调试编译且不使用个人签名；只有 `personal/soutu` 构建使用签名密钥。

个人签名通过仓库 Secrets 提供：`PERSONAL_KEYSTORE_BASE64`、`PERSONAL_KEY_ALIAS`、`PERSONAL_KEY_PASSWORD`、`PERSONAL_STORE_PASSWORD`。不使用或修改官方 git-crypt 签名文件。公开证书指纹记录在 `personal/signing-certificate.sha256`，CI 会校验 APK 的包名、分享入口、ARM64 组件及该签名。首次生成的个人密钥须永久备份；丢失后无法给现有安装包签名升级。

本地发布构建需配置同一套签名环境变量（不要写入仓库）：

```powershell
$env:ORG_GRADLE_PROJECT_personalBuild = 'true'
# BREEZE_PERSONAL_KEYSTORE：密钥文件路径
# BREEZE_PERSONAL_KEY_ALIAS / BREEZE_PERSONAL_KEY_PASSWORD / BREEZE_PERSONAL_STORE_PASSWORD
flutter build apk --release --target-platform android-arm64 `
  --build-name 3.1.3-soutu.1 --build-number 1000001 `
  --dart-define=BREEZE_UPDATE_REPOSITORY=Restay152/Breeze
```

个人版仅查询自己的 Releases，不回退到官方版本 API；构建不传入 Sentry DSN。版本号采用「上游版本-soutu.构建序号」，Android versionCode 为 1000000 加 Actions 构建序号。

## 验证范围

自动测试覆盖：上传参数、状态与结果接口、来源映射和去重、部分结果与空结果、限流和非 JSON、断网重试、取消后的旧结果隔离、超时、无扩展名分享文件、图片压缩和个人版本比较。网站接口为实际观察到的非正式接口，改版后可能需要更新插件。

安装到手机后需实际检查：冷启动分享、应用已打开时分享、应用锁完成后接收、多图拒绝，以及已配置图源的详情→阅读器。这些设备及图源登录相关步骤不能由离线测试代替。
