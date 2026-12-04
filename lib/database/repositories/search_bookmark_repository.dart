import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 搜索书签仓库。
abstract interface class SearchBookmarkRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'SearchBookmark';

  Future<SearchBookmark?> getById(int id);

  Future<SearchBookmark?> getByKey(String uniqueKey);

  Future<List<SearchBookmark>> getAll();

  Future<int> count();

  Future<int> put(SearchBookmark value);

  Future<int> removeById(int id);

  Future<int> removeAll();
}

class SqliteSearchBookmarkRepository implements SearchBookmarkRepository {
  final BreezeDatabase db;

  const SqliteSearchBookmarkRepository(this.db);

  static const String table = SearchBookmarkRepository.table;

  @override
  Future<SearchBookmark?> getById(int id) async => decodeRecordJson(
    await rust.dbBookmarksGetById(handle: db.activeHandle, id: id),
    SearchBookmark.fromJson,
  );

  @override
  Future<SearchBookmark?> getByKey(String uniqueKey) async => decodeRecordJson(
    await rust.dbBookmarksGetByKey(
      handle: db.activeHandle,
      uniqueKey: uniqueKey,
    ),
    SearchBookmark.fromJson,
  );

  @override
  Future<List<SearchBookmark>> getAll() async => decodeRecordsJson(
    await rust.dbBookmarksGetAll(handle: db.activeHandle),
    SearchBookmark.fromJson,
  );

  @override
  Future<int> count() => rust.dbBookmarksCount(handle: db.activeHandle);

  @override
  Future<int> put(SearchBookmark value) async {
    final id = await rust.dbBookmarksPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<int> removeById(int id) =>
      rust.dbBookmarksRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeAll() => rust.dbBookmarksRemoveAll(handle: db.activeHandle);
}
