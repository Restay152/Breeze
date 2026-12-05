/// 原生平台：打开本地 SQLite（含 schema 迁移与旧 ObjectBox 数据导入）。
library;

import 'package:zephyr/database/database.dart';
import 'package:zephyr/database/sqlite_database.dart';

/// 打开本地数据库。
Future<Database> openDatabase({
  required String path,
  required String legacyObjectBoxDir,
  bool archiveLegacyData = false,
}) {
  return SqliteDatabase.open(
    path: path,
    legacyObjectBoxDir: legacyObjectBoxDir,
    archiveLegacyData: archiveLegacyData,
  );
}
