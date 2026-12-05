# breeze-server

Breeze 的**单用户、无鉴权**后端服务：复用 `../breeze-core`（同一套 SQLite 存储层与
QuickJS 插件运行时），把插件调用、图片下载、下载库与用户数据以 HTTP + WebSocket 暴露给
C/S 原生客户端和 Web 瘦客户端。

> 没有账号体系、没有 token，**不要直接暴露到公网**。默认监听 `0.0.0.0:8080`，
> 仅适合本机或可信局域网。

## 启动

```bash
cd rust
cargo run -p breeze-server -- --host 0.0.0.0 --port 8080 --data-dir ./breeze_data
```

| 参数 | 环境变量 | 默认值 | 说明 |
|------|----------|--------|------|
| `--host` | `BREEZE_HOST` | `0.0.0.0` | 监听地址（必须是 IP） |
| `--port` | `BREEZE_PORT` | `8080` | 监听端口 |
| `--data-dir` | `BREEZE_DATA_DIR` | `./breeze_data` | 数据目录 |

启动时：

1. 建目录 → 打开 `<data-dir>/breeze.sqlite3`（与 App 相同的 v3 schema，`PRAGMA user_version = 3`）；
2. 首次启动把内置插件（Bika / 禁漫）写入 `PluginInfo` + `PluginScript`；
3. 注册 QJS 宿主路由 + 无 GUI 的默认宿主工具（`dart.getAppVersion` / `dart.getLocaleInfo` / `flutter.showToast`）；
4. 打开 CORS（来源放开、不携带凭据），供 Web 客户端跨域调用。

下载资产目录：`<data-dir>/downloads`，布局与 App 的 `DownloadAssetStore` 一致：

```text
downloads/f_<hash(source)>/f_<hash(comicId)>/f_<hash(chapterId)>/f_<hash(assetKey)>
```

`hash` 是 `xxh3_128` 的十进制表示（`encode_path`），因此插件返回的任何外部值都不会
直接进入路径。

## API

全部端点位于 `/api/v1` 下。所有错误都用统一结构返回：

```json
{ "error": { "code": 404, "message": "..." } }
```

### 跨域（CORS）与浏览器客户端

Web 瘦客户端（Flutter Web / WASM）与 `:8080` 不同源，浏览器会强制检查 CORS。
服务端的行为（实现见 `src/routes/mod.rs` 的 `cors()`）：

| 项 | 值 | 说明 |
|----|----|------|
| `Access-Control-Allow-Origin` | `*` | 所有 HTTP 响应都带，**包括** `4xx` / `5xx`、`405`、404 fallback 与 `304` |
| `Access-Control-Allow-Methods` | `GET, HEAD, POST, PUT, PATCH, DELETE` | 显式列举（不用 `*`，部分 WebView 不认通配符） |
| `Access-Control-Allow-Headers` | 回显 `Access-Control-Request-Headers` | 客户端可自带 `Content-Type` / `If-None-Match` 等头，无需服务端白名单 |
| `Access-Control-Expose-Headers` | `ETag`, `Content-Disposition` | 否则 JS 读不到资产 `ETag`（304 缓存）与导出文件名 |
| `Access-Control-Max-Age` | `7200` | 预检结果缓存 2 小时（Chrome 上限），省掉每个 JSON 请求的一次往返 |

`OPTIONS` 预检由中间件直接短路返回 `200`（空 body），不进路由匹配，所以未注册路径
上的预检也是成功响应；真正的请求再返回 `404` / `405`，并且照样带 CORS 头。

不启用 `Access-Control-Allow-Credentials`：服务端没有账号体系，浏览器也不会带 Cookie，
而 `Allow-Origin: *` 与凭据本身就互斥。

**WebSocket**：浏览器不按 CORS 规则校验 WS 握手（它只发 `Origin`，不做预检），
服务端也不做同源校验、没有 Origin 白名单 —— 与「单用户、可信局域网」的定位一致。
带 `Origin` 的跨源升级由 `tests/cors.rs` 覆盖。

**浏览器下载**：导出端点返回 `Content-Disposition: attachment; filename="<ASCII 兜底>";
filename*=UTF-8''<百分号编码原名>`。漫画标题常是中文，只给 `filename=` 时浏览器会退化成
按 URL 最后一段（`export`）命名；带 `filename*` 的浏览器优先用 UTF-8 名字。

### 健康与自省

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/v1/health` | 版本、schema 版本、运行时长、数据目录 |
| GET | `/api/v1/collections` | 用户数据表清单（字段白名单 / 是否软删除） |

### 插件与在线代理

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/v1/plugins?includeDeleted=` | 插件元数据列表（不含脚本正文） |
| POST | `/api/v1/plugins/install` | `{uuid, name?, version?, script, revision?, debug?, debugUrl?}` |
| PATCH | `/api/v1/plugins/{uuid}` | `{isEnabled?, debug?, debugUrl?, sortOrder?, name?, version?, script?}` |
| DELETE | `/api/v1/plugins/{uuid}` | 软删除（墓碑）+ 释放 runtime |
| GET | `/api/v1/plugins/{uuid}/config` | 插件配置对象 |
| PUT | `/api/v1/plugins/{uuid}/config` | 覆盖配置对象（`{config:{...}}` 或裸对象） |
| POST | `/api/v1/plugins/{uuid}/call` | `{fnPath, args, runtimeName?}`；首次调用会懒安装 bundle 并跑 `init` |
| GET | `/api/v1/plugins/{uuid}/image?url=&deobfuscate=&timeoutMs=` | 代理拉图（默认对禁漫插件反混淆） |
| POST | `/api/v1/plugins/{uuid}/image` | 同上，参数在 body |

`call` 的返回值：插件返回 JSON 时是 `{source, fnPath, data}`；返回二进制
（`Uint8Array`）时直接透传 `application/octet-stream`。

### 运行时网络

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/v1/runtime/network` | 当前代理 / DoH / TLS / 内网放行 / 请求阻断 |
| PUT | `/api/v1/runtime/network` | 局部覆盖，只改请求里出现的字段；立刻落库 |

配置持久化在服务端 SQLite 的 `app_meta`（键 `server.network_config`），
`AppState::new` 启动时读回并应用，所以重启 `breeze-server` 不会丢代理 / DoH /
TLS 设置。写入顺序是「先应用到全局 HTTP 客户端，成功后再落库」。

```json
{
  "proxy": "http://127.0.0.1:7890",
  "socks5Proxy": "",
  "dohEnabled": false,
  "dohProviders": [],
  "tlsVerify": false,
  "allowPrivateNetwork": true,
  "requestsBlocked": false
}
```

### 下载库与资产

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/v1/downloads/comics?limit=&offset=` | 轻量列表（不含 `chapters` / `detailJson`） |
| GET | `/api/v1/downloads/comics/{source}/{comicId}` | 详情 + 章节摘要 |
| GET | `/api/v1/downloads/comics/{source}/{comicId}/chapters/{chapterKey}` | 章节分页 + `assetUrl` |
| DELETE | `/api/v1/downloads/comics/{source}/{comicId}` | 软删除记录 + 清理目录 |
| DELETE | `/api/v1/downloads/comics/{source}/{comicId}/chapters/{chapterKey}` | 删除单章 + 清理目录 |
| GET | `/api/v1/downloads/assets?source=&comicId=&chapterId=&path=` | 图片字节，带 `Content-Type` / `ETag` / `Cache-Control: immutable` |
| GET | `/api/v1/downloads/comics/{source}/{comicId}/export?format=zip\|cbz&chapters=a,b` | **流式** Store 模式 ZIP/CBZ（不落临时文件） |

`assetUrl` 形如
`/api/v1/downloads/assets?source=…&comicId=…&chapterId=…&path=…`，可直接给 `<img src>`。
重复请求可带 `ETag` 查询参数或 `If-None-Match` 头，命中返回 `304`。

导出包里包含 `metadata.json`、`chapters.json` 以及
`<序号> - <章节标题>/<页序号>.<扩展名>` 的图片，全部 `Store`（不二次压缩）。

### 下载队列

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/api/v1/downloads/tasks` | 全部任务（内存队列） |
| POST | `/api/v1/downloads/tasks` | `{source, comicId, title?, chapters?, deobfuscate?, imageTimeoutMs?}` → `202` |
| POST | `/api/v1/downloads/tasks/{taskKey}/cancel` | 请求取消（运行中会在下一页检查点退出） |
| POST | `/api/v1/downloads/tasks/{taskKey}/retry` | 重新入队 |
| DELETE | `/api/v1/downloads/tasks/{taskKey}` | 从队列移除（仅限已结束任务） |

`taskKey` = `{source}:{comicId}`（非路径安全字符替换为 `_`）。同一本漫画只有一个任务：
重复 `POST` 时若任务仍在**排队**，新请求的 `chapters` 会并进原任务（任一侧为空表示整本，
不参与合并）；任务已**运行**时直接返回既有任务，客户端要追加章节需要先取消再重新入队。

worker 串行执行：
调 `getComicDetail` → `getChapter` → `fetchImageBytes` 逐页下载（禁漫插件自动反混淆）
→ 原子写盘 → 提交 `UnifiedComicDownload`。

### 实时事件（WebSocket）

| 方法 | 路径 | 说明 |
|------|------|------|
| GET (WS) | `/api/v1/ws` | WebSocket 订阅：`hello` / `download.task` / `download.progress` / `db.change` / `pong` |

连接建立后首帧推送 `hello`，之后按 `{"kind","at","data"}` 推送实时事件；客户端可发送 `{"type":"ping"}` 或 `{"type":"subscribe","kinds":[...]}` 过滤订阅。`db.change` 来自 SQLite 的 `update_hook`（`ChangeBus`），`data.tables` 是本次提交写过的表名，可用于让客户端与 Web 端精准失效缓存。

### 用户数据

九张表形状一致，共用一对端点：

```text
GET    /api/v1/{collection}?includeDeleted=&all=&limit=&offset=
GET    /api/v1/{collection}/{key}
PUT    /api/v1/{collection}/{key}     返回 201（新建）/ 200（更新）
DELETE /api/v1/{collection}/{key}
```

| `{collection}` | 表 | 主键 | 删除语义 |
|----------------|----|------|----------|
| `favorites` | `UnifiedComicFavorite` | `uniqueKey` | 软删除 + 清展示字段 |
| `histories` | `UnifiedComicHistory` | `uniqueKey` | 软删除 + 清展示字段 |
| `folders` | `ComicFolder` | `uniqueKey` | 写 `deletedAt` |
| `links` | `ComicLink` | `uniqueKey` | 写 `deletedAt` |
| `follows` | `ComicFollow` | `uniqueKey` | 软删除 |
| `read-preferences` | `ComicReadPreference` | `uniqueKey` | 软删除 |
| `read-chapters` | `ComicReadChapter` | `uniqueKey` | 物理删除（无墓碑列） |
| `search-bookmarks` | `SearchBookmark` | `uniqueKey` | 物理删除（无墓碑列） |
| `settings` | `UserSetting` | `id` | 物理删除 |

写入的列名必须在白名单内（见 `/api/v1/collections`），未知列直接 `400`，避免拼写错误
被静默忽略，也避免 SQL 注入。

## 代码结构

```text
src/
├── main.rs                  # 参数解析 + 启动 + 优雅退出
├── lib.rs                   # 模块导出与 app(state)
├── config.rs                # CLI / 环境变量 / 默认值 / 路径
├── state.rs                 # AppState：db + plugins + downloads + events
├── error.rs                 # ApiError → 统一 JSON 错误
├── events.rs                # 广播总线 + ChangeBus 桥接
├── db/
│   ├── mod.rs               # Db：打开、迁移、JSON 参数化读写
│   ├── plugins.rs           # PluginInfo / PluginScript / PluginConfig
│   ├── downloads.rs         # UnifiedComicDownload 与 chapters JSON
│   └── userdata.rs          # 九张表的 TableSpec + 通用读写
├── services/
│   ├── plugin_runtime.rs    # 懒安装 bundle / init / call / fetchImage
│   ├── download_worker.rs   # 内存队列 + worker + 进度事件
│   ├── export.rs            # 流式 ZIP/CBZ
│   └── image.rs             # 魔数嗅探 Content-Type
└── routes/                  # health / plugins / runtime / downloads / events / userdata
```

## 测试

```bash
cd rust
cargo test -p breeze-server     # 单元 + 集成（含本地 mock 图源、ZIP 校验、路径穿越拒绝）
cargo test -p breeze-core       # 内核：schema 初始化与迁移、路径编码、QJS
```

集成测试用 `tower::ServiceExt::oneshot` 在进程内调用路由（不起端口），下载链路的
mock 图源用临时 axum 监听器；导出结果用 `zip::ZipArchive` 校验。
