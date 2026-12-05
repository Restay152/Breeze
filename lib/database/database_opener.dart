/// 打开应用数据层的唯一入口（按平台选择实现）。
///
/// - 原生平台：`database_opener_io.dart` → `SqliteDatabase`（本地 SQLite + FRB）；
/// - Web（`dart2wasm`）：`database_opener_web.dart` → `RemoteDatabase`
///   （连 `breeze-server`，全部数据与插件执行都在服务端）。
///
/// `Database.open` 只转发到这里，业务代码不需要知道当前是哪种实现。
library;

export 'package:zephyr/database/database_opener_io.dart'
    if (dart.library.js_interop) 'package:zephyr/database/database_opener_web.dart';
