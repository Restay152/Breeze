import 'dart:convert';

import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 下载任务仓库。
abstract interface class DownloadTaskRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'DownloadTask';

  Future<DownloadTask?> getById(int id);

  Future<List<DownloadTask>> getAll();

  Future<List<DownloadTask>> listIncomplete();

  Future<List<DownloadTask>> listCompleted();

  Future<List<DownloadTask>> listByComicId(String comicId);

  Future<int> count();

  Future<int> countIncomplete();

  Future<int> put(DownloadTask value);

  Future<List<int>> putMany(List<DownloadTask> values);

  Future<int> removeById(int id);

  Future<int> removeByIds(List<int> ids);

  Future<int> removeAll();

  /// 单事务：写下载记录 + 下载书架根链接。
  Future<int> saveDownloadRecordWithRootLink({
    required UnifiedComicDownload record,
    required String linkUniqueKey,
    required String linkComicKey,
    required String deviceId,
  });

  Stream<List<DownloadTask>> watchIncomplete();

  Stream<List<DownloadTask>> watchCompleted();
}

class SqliteDownloadTaskRepository implements DownloadTaskRepository {
  final BreezeDatabase db;

  const SqliteDownloadTaskRepository(this.db);

  static const String table = DownloadTaskRepository.table;

  @override
  Future<DownloadTask?> getById(int id) async => decodeRecordJson(
    await rust.dbDownloadTasksGetById(handle: db.activeHandle, id: id),
    DownloadTask.fromJson,
  );

  @override
  Future<List<DownloadTask>> getAll() async => decodeRecordsJson(
    await rust.dbDownloadTasksGetAll(handle: db.activeHandle),
    DownloadTask.fromJson,
  );

  @override
  Future<List<DownloadTask>> listIncomplete() async => decodeRecordsJson(
    await rust.dbDownloadTasksListIncomplete(handle: db.activeHandle),
    DownloadTask.fromJson,
  );

  @override
  Future<List<DownloadTask>> listCompleted() async => decodeRecordsJson(
    await rust.dbDownloadTasksListCompleted(handle: db.activeHandle),
    DownloadTask.fromJson,
  );

  @override
  Future<List<DownloadTask>> listByComicId(String comicId) async =>
      decodeRecordsJson(
        await rust.dbDownloadTasksListByComicId(
          handle: db.activeHandle,
          comicId: comicId,
        ),
        DownloadTask.fromJson,
      );

  @override
  Future<int> count() => rust.dbDownloadTasksCount(handle: db.activeHandle);

  /// 未完成任务数（`isCompleted = 0`），下载队列长度用。
  @override
  Future<int> countIncomplete() =>
      rust.dbDownloadTasksCountIncomplete(handle: db.activeHandle);

  @override
  Future<int> put(DownloadTask value) async {
    final id = await rust.dbDownloadTasksPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<DownloadTask> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbDownloadTasksPutMany(
      handle: db.activeHandle,
      recordsJson: jsonEncode([for (final value in values) value.toJson()]),
    );
    for (var index = 0; index < values.length; index++) {
      values[index].id = ids[index].toInt();
    }
    return <int>[for (final id in ids) id.toInt()];
  }

  @override
  Future<int> removeById(int id) =>
      rust.dbDownloadTasksRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeByIds(List<int> ids) async {
    if (ids.isEmpty) return 0;
    return rust.dbDownloadTasksRemoveByIds(
      handle: db.activeHandle,
      ids: Int64List.fromList(ids),
    );
  }

  @override
  Future<int> removeAll() =>
      rust.dbDownloadTasksRemoveAll(handle: db.activeHandle);

  /// 下载记录 + 根目录下载链接同事务提交。
  ///
  /// 下载完成时两者必须原子落库：记录写成功但链接缺失会让书架看不到这本
  /// 下载，链接写成功但记录缺失则是悬空链接（事务在 Rust 侧）。
  /// 链接已存在且未软删除时不动它（与 `ComicLinkService.addComic` 一致）。
  @override
  Future<int> saveDownloadRecordWithRootLink({
    required UnifiedComicDownload record,
    required String linkUniqueKey,
    required String linkComicKey,
    required String deviceId,
  }) async {
    final id = await rust.dbDownloadTasksSaveDownloadRecordWithRootLink(
      handle: db.activeHandle,
      recordJson: jsonEncode(record.toJson()),
      linkUniqueKey: linkUniqueKey,
      linkComicKey: linkComicKey,
      deviceId: deviceId,
    );
    record.id = id;
    return id;
  }

  @override
  Stream<List<DownloadTask>> watchIncomplete() async* {
    yield await listIncomplete();
    yield* db.changes
        .where((tables) => tables.contains(table))
        .asyncMap((_) => listIncomplete());
  }

  @override
  Stream<List<DownloadTask>> watchCompleted() async* {
    yield await listCompleted();
    yield* db.changes
        .where((tables) => tables.contains(table))
        .asyncMap((_) => listCompleted());
  }
}
