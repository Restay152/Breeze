import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 漫画阅读偏好仓库（阅读模式与逐漫画覆盖项）。
abstract interface class ComicReadPreferenceRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'ComicReadPreference';

  Future<ComicReadPreference?> getByKey(String uniqueKey);

  Future<List<ComicReadPreference>> getAll();

  Future<List<ComicReadPreference>> listActive();

  Future<int> count();

  Future<int> put(ComicReadPreference value);

  Future<List<int>> putMany(List<ComicReadPreference> values);

  Future<int> removeAll();
}

class SqliteComicReadPreferenceRepository
    implements ComicReadPreferenceRepository {
  final BreezeDatabase db;

  const SqliteComicReadPreferenceRepository(this.db);

  static const String table = ComicReadPreferenceRepository.table;

  @override
  Future<ComicReadPreference?> getByKey(String uniqueKey) async =>
      decodeRecordJson(
        await rust.dbReadPreferencesGetByKey(
          handle: db.activeHandle,
          uniqueKey: uniqueKey,
        ),
        ComicReadPreference.fromJson,
      );

  @override
  Future<List<ComicReadPreference>> getAll() async => decodeRecordsJson(
    await rust.dbReadPreferencesGetAll(handle: db.activeHandle),
    ComicReadPreference.fromJson,
  );

  @override
  Future<List<ComicReadPreference>> listActive() async => decodeRecordsJson(
    await rust.dbReadPreferencesListActive(handle: db.activeHandle),
    ComicReadPreference.fromJson,
  );

  @override
  Future<int> count() => rust.dbReadPreferencesCount(handle: db.activeHandle);

  @override
  Future<int> put(ComicReadPreference value) async {
    final id = await rust.dbReadPreferencesPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<ComicReadPreference> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbReadPreferencesPutMany(
      handle: db.activeHandle,
      recordsJson: jsonEncode([for (final value in values) value.toJson()]),
    );
    for (var index = 0; index < values.length; index++) {
      values[index].id = ids[index].toInt();
    }
    return <int>[for (final id in ids) id.toInt()];
  }

  @override
  Future<int> removeAll() =>
      rust.dbReadPreferencesRemoveAll(handle: db.activeHandle);
}

/// 已读章节仓库。
abstract interface class ComicReadChapterRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'ComicReadChapter';

  Future<ComicReadChapter?> getByKey(String uniqueKey);

  Future<List<ComicReadChapter>> listByComic({
    required String source,
    required String comicId,
  });

  Future<List<ComicReadChapter>> getAll();

  Future<int> count();

  Future<int> put(ComicReadChapter value);

  Future<List<int>> putMany(List<ComicReadChapter> values);

  Future<int> removeAll();
}

class SqliteComicReadChapterRepository implements ComicReadChapterRepository {
  final BreezeDatabase db;

  const SqliteComicReadChapterRepository(this.db);

  static const String table = ComicReadChapterRepository.table;

  @override
  Future<ComicReadChapter?> getByKey(String uniqueKey) async =>
      decodeRecordJson(
        await rust.dbReadChaptersGetByKey(
          handle: db.activeHandle,
          uniqueKey: uniqueKey,
        ),
        ComicReadChapter.fromJson,
      );

  @override
  Future<List<ComicReadChapter>> listByComic({
    required String source,
    required String comicId,
  }) async => decodeRecordsJson(
    await rust.dbReadChaptersListByComic(
      handle: db.activeHandle,
      source: source,
      comicId: comicId,
    ),
    ComicReadChapter.fromJson,
  );

  @override
  Future<List<ComicReadChapter>> getAll() async => decodeRecordsJson(
    await rust.dbReadChaptersGetAll(handle: db.activeHandle),
    ComicReadChapter.fromJson,
  );

  @override
  Future<int> count() => rust.dbReadChaptersCount(handle: db.activeHandle);

  @override
  Future<int> put(ComicReadChapter value) async {
    final id = await rust.dbReadChaptersPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<ComicReadChapter> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbReadChaptersPutMany(
      handle: db.activeHandle,
      recordsJson: jsonEncode([for (final value in values) value.toJson()]),
    );
    for (var index = 0; index < values.length; index++) {
      values[index].id = ids[index].toInt();
    }
    return <int>[for (final id in ids) id.toInt()];
  }

  @override
  Future<int> removeAll() =>
      rust.dbReadChaptersRemoveAll(handle: db.activeHandle);
}
