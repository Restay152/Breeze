import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 追更仓库。
abstract interface class ComicFollowRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'ComicFollow';

  Future<ComicFollow?> getById(int id);

  Future<ComicFollow?> getByKey(String uniqueKey);

  Future<List<ComicFollow>> getAll();

  Future<List<ComicFollow>> listActive();

  Future<int> count();

  Future<int> put(ComicFollow value);

  Future<List<int>> putMany(List<ComicFollow> values);

  Future<int> removeAll();
}

class SqliteComicFollowRepository implements ComicFollowRepository {
  final BreezeDatabase db;

  const SqliteComicFollowRepository(this.db);

  static const String table = ComicFollowRepository.table;

  @override
  Future<ComicFollow?> getById(int id) async => decodeRecordJson(
    await rust.dbFollowsGetById(handle: db.activeHandle, id: id),
    ComicFollow.fromJson,
  );

  @override
  Future<ComicFollow?> getByKey(String uniqueKey) async => decodeRecordJson(
    await rust.dbFollowsGetByKey(handle: db.activeHandle, uniqueKey: uniqueKey),
    ComicFollow.fromJson,
  );

  @override
  Future<List<ComicFollow>> getAll() async => decodeRecordsJson(
    await rust.dbFollowsGetAll(handle: db.activeHandle),
    ComicFollow.fromJson,
  );

  @override
  Future<List<ComicFollow>> listActive() async => decodeRecordsJson(
    await rust.dbFollowsListActive(handle: db.activeHandle),
    ComicFollow.fromJson,
  );

  @override
  Future<int> count() => rust.dbFollowsCount(handle: db.activeHandle);

  @override
  Future<int> put(ComicFollow value) async {
    final id = await rust.dbFollowsPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<ComicFollow> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbFollowsPutMany(
      handle: db.activeHandle,
      recordsJson: jsonEncode([for (final value in values) value.toJson()]),
    );
    for (var index = 0; index < values.length; index++) {
      values[index].id = ids[index].toInt();
    }
    return <int>[for (final id in ids) id.toInt()];
  }

  @override
  Future<int> removeAll() => rust.dbFollowsRemoveAll(handle: db.activeHandle);
}
