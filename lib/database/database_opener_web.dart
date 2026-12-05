/// Web：打开远端数据层（连 `breeze-server`）。
///
/// 本地路径参数在 Web 上没有意义，这里只按「已保存的服务器地址 → 同源地址」
/// 的顺序确定 `serverUrl`，探活成功后返回 [RemoteDatabase]。
library;

import 'package:zephyr/database/database.dart';
import 'package:zephyr/network/server/remote_database.dart';

/// 打开远端数据库。
///
/// [path] 与 [legacyObjectBoxDir] 只为了与原生实现签名一致，Web 上忽略。
Future<Database> openDatabase({
  required String path,
  required String legacyObjectBoxDir,
  bool archiveLegacyData = false,
}) {
  return RemoteDatabase.open();
}
