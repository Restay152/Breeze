import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 统一收藏仓库（软删除即同步墓碑）。
abstract interface class UnifiedComicFavoriteRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'UnifiedComicFavorite';

  Future<UnifiedComicFavorite?> getById(int id);

  Future<UnifiedComicFavorite?> getByKey(String uniqueKey);

  /// 批量按 uniqueKey 取行（`IN` 分块，避免 SQLite 变量上限）。
  Future<List<UnifiedComicFavorite>> getByKeys(List<String> uniqueKeys);

  Future<List<UnifiedComicFavorite>> getAll();

  /// 按来源取 uniqueKey（删除插件清理用，只读键不解码整行）。
  Future<List<String>> listKeysBySource(String source);

  Future<List<UnifiedComicFavorite>> listActive();

  Future<List<String>> listActiveKeys();

  Future<int> count();

  Future<int> put(UnifiedComicFavorite value);

  Future<List<int>> putMany(List<UnifiedComicFavorite> values);

  Future<int> markDeletedByKey(String uniqueKey);

  Future<int> markDeletedByKeys(Iterable<String> uniqueKeys);

  Future<int> removeById(int id);

  Future<int> removeAll();

  Stream<List<UnifiedComicFavorite>> watchActive();

  Stream<Set<String>> watchActiveKeys();
}

class SqliteUnifiedComicFavoriteRepository
    implements UnifiedComicFavoriteRepository {
  final BreezeDatabase db;

  const SqliteUnifiedComicFavoriteRepository(this.db);

  static const String table = UnifiedComicFavoriteRepository.table;

  @override
  Future<UnifiedComicFavorite?> getById(int id) async => decodeRecordJson(
    await rust.dbFavoritesGetById(handle: db.activeHandle, id: id),
    UnifiedComicFavorite.fromJson,
  );

  @override
  Future<UnifiedComicFavorite?> getByKey(String uniqueKey) async =>
      decodeRecordJson(
        await rust.dbFavoritesGetByKey(
          handle: db.activeHandle,
          uniqueKey: uniqueKey,
        ),
        UnifiedComicFavorite.fromJson,
      );

  @override
  Future<List<UnifiedComicFavorite>> getByKeys(List<String> uniqueKeys) async =>
      decodeRecordsJson(
        await rust.dbFavoritesGetByKeys(
          handle: db.activeHandle,
          uniqueKeys: uniqueKeys,
        ),
        UnifiedComicFavorite.fromJson,
      );

  @override
  Future<List<UnifiedComicFavorite>> getAll() async => decodeRecordsJson(
    await rust.dbFavoritesGetAll(handle: db.activeHandle),
    UnifiedComicFavorite.fromJson,
  );

  @override
  Future<List<String>> listKeysBySource(String source) =>
      rust.dbFavoritesListKeysBySource(handle: db.activeHandle, source: source);

  @override
  Future<List<UnifiedComicFavorite>> listActive() async => decodeRecordsJson(
    await rust.dbFavoritesListActive(handle: db.activeHandle),
    UnifiedComicFavorite.fromJson,
  );

  @override
  Future<List<String>> listActiveKeys() =>
      rust.dbFavoritesListActiveKeys(handle: db.activeHandle);

  @override
  Future<int> count() => rust.dbFavoritesCount(handle: db.activeHandle);

  @override
  Future<int> put(UnifiedComicFavorite value) async {
    final id = await rust.dbFavoritesPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<UnifiedComicFavorite> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbFavoritesPutMany(
      handle: db.activeHandle,
      recordsJson: jsonEncode([for (final value in values) value.toJson()]),
    );
    for (var index = 0; index < values.length; index++) {
      values[index].id = ids[index].toInt();
    }
    return <int>[for (final id in ids) id.toInt()];
  }

  /// 软删除（同步墓碑）：单条入口，复用 [markDeletedByKeys] 的同一份 SQL。
  @override
  Future<int> markDeletedByKey(String uniqueKey) =>
      markDeletedByKeys([uniqueKey]);

  /// 批量软删除收藏，按 SQLite 变量上限分块，整个批次在一个事务内完成。
  @override
  Future<int> markDeletedByKeys(Iterable<String> uniqueKeys) async {
    final keys = uniqueKeys.toList(growable: false);
    if (keys.isEmpty) return 0;
    return rust.dbFavoritesMarkDeletedByKeys(
      handle: db.activeHandle,
      uniqueKeys: keys,
    );
  }

  @override
  Future<int> removeById(int id) =>
      rust.dbFavoritesRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeAll() => rust.dbFavoritesRemoveAll(handle: db.activeHandle);

  @override
  Stream<List<UnifiedComicFavorite>> watchActive() async* {
    yield await listActive();
    yield* db.changes
        .where((tables) => tables.contains(table))
        .asyncMap((_) => listActive());
  }

  /// 订阅未删除收藏的键集合：先发当前快照，之后每次表变更重新查询。
  @override
  Stream<Set<String>> watchActiveKeys() async* {
    yield (await listActiveKeys()).toSet();
    yield* db.changes
        .where((tables) => tables.contains(table))
        .asyncMap((_) async => (await listActiveKeys()).toSet());
  }
}

/// 统一阅读历史仓库（软删除即同步墓碑）。
abstract interface class UnifiedComicHistoryRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'UnifiedComicHistory';

  Future<UnifiedComicHistory?> getById(int id);

  Future<UnifiedComicHistory?> getByKey(String uniqueKey);

  /// 批量按 uniqueKey 取行（`IN` 分块，避免 SQLite 变量上限）。
  Future<List<UnifiedComicHistory>> getByKeys(List<String> uniqueKeys);

  Future<List<UnifiedComicHistory>> getAll();

  /// 按来源取 uniqueKey（删除插件清理用，只读键不解码整行）。
  Future<List<String>> listKeysBySource(String source);

  Future<List<UnifiedComicHistory>> listActive({
    bool ascending = false,
    int? limit,
    int? offset,
  });

  /// 追更页加载用：整表历史查询与解码不占 UI isolate。
  Future<List<UnifiedComicHistory>> listActiveInWorker();

  Future<int> count();

  Future<int> put(UnifiedComicHistory value);

  /// 阅读器周期保存专用：单条 upsert 走 Rust 侧的阻塞线程池。
  Future<int> putInWorker(UnifiedComicHistory value);

  Future<List<int>> putMany(List<UnifiedComicHistory> values);

  Future<int> markDeletedByKey(String uniqueKey);

  Future<int> markDeletedByKeys(Iterable<String> uniqueKeys);

  Future<int> removeById(int id);

  Future<int> removeAll();

  Stream<List<UnifiedComicHistory>> watchActive({bool ascending = false});
}

class SqliteUnifiedComicHistoryRepository
    implements UnifiedComicHistoryRepository {
  final BreezeDatabase db;

  const SqliteUnifiedComicHistoryRepository(this.db);

  static const String table = UnifiedComicHistoryRepository.table;

  @override
  Future<UnifiedComicHistory?> getById(int id) async => decodeRecordJson(
    await rust.dbHistoriesGetById(handle: db.activeHandle, id: id),
    UnifiedComicHistory.fromJson,
  );

  @override
  Future<UnifiedComicHistory?> getByKey(String uniqueKey) async =>
      decodeRecordJson(
        await rust.dbHistoriesGetByKey(
          handle: db.activeHandle,
          uniqueKey: uniqueKey,
        ),
        UnifiedComicHistory.fromJson,
      );

  @override
  Future<List<UnifiedComicHistory>> getByKeys(List<String> uniqueKeys) async =>
      decodeRecordsJson(
        await rust.dbHistoriesGetByKeys(
          handle: db.activeHandle,
          uniqueKeys: uniqueKeys,
        ),
        UnifiedComicHistory.fromJson,
      );

  @override
  Future<List<UnifiedComicHistory>> getAll() async => decodeRecordsJson(
    await rust.dbHistoriesGetAll(handle: db.activeHandle),
    UnifiedComicHistory.fromJson,
  );

  @override
  Future<List<String>> listKeysBySource(String source) =>
      rust.dbHistoriesListKeysBySource(handle: db.activeHandle, source: source);

  @override
  Future<List<UnifiedComicHistory>> listActive({
    bool ascending = false,
    int? limit,
    int? offset,
  }) async => decodeRecordsJson(
    await rust.dbHistoriesListActive(
      handle: db.activeHandle,
      ascending: ascending,
      limit: limit,
      offset: offset,
    ),
    UnifiedComicHistory.fromJson,
  );

  /// 追更页加载用：排序列在 Rust 侧生成，查询与解码都不占调用方 isolate。
  @override
  Future<List<UnifiedComicHistory>> listActiveInWorker() => listActive();

  @override
  Future<int> count() => rust.dbHistoriesCount(handle: db.activeHandle);

  @override
  Future<int> put(UnifiedComicHistory value) async {
    final id = await rust.dbHistoriesPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  /// 阅读器周期保存专用：新行插入时把 id 返回给调用方自行赋值。
  @override
  Future<int> putInWorker(UnifiedComicHistory value) => put(value);

  @override
  Future<List<int>> putMany(List<UnifiedComicHistory> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbHistoriesPutMany(
      handle: db.activeHandle,
      recordsJson: jsonEncode([for (final value in values) value.toJson()]),
    );
    for (var index = 0; index < values.length; index++) {
      values[index].id = ids[index].toInt();
    }
    return <int>[for (final id in ids) id.toInt()];
  }

  /// 软删除（同步墓碑）：单条入口，复用 [markDeletedByKeys] 的同一份 SQL。
  @override
  Future<int> markDeletedByKey(String uniqueKey) =>
      markDeletedByKeys([uniqueKey]);

  /// 批量软删除历史，按 SQLite 变量上限分块，整个批次在一个事务内完成。
  @override
  Future<int> markDeletedByKeys(Iterable<String> uniqueKeys) async {
    final keys = uniqueKeys.toList(growable: false);
    if (keys.isEmpty) return 0;
    return rust.dbHistoriesMarkDeletedByKeys(
      handle: db.activeHandle,
      uniqueKeys: keys,
    );
  }

  @override
  Future<int> removeById(int id) =>
      rust.dbHistoriesRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeAll() => rust.dbHistoriesRemoveAll(handle: db.activeHandle);

  @override
  Stream<List<UnifiedComicHistory>> watchActive({
    bool ascending = false,
  }) async* {
    yield await listActive(ascending: ascending);
    yield* db.changes
        .where((tables) => tables.contains(table))
        .asyncMap((_) => listActive(ascending: ascending));
  }
}

/// 统一下载记录仓库（下载入口/阅读器/备份共用）。
abstract interface class UnifiedComicDownloadRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'UnifiedComicDownload';

  Future<UnifiedComicDownload?> getById(int id);

  Future<UnifiedComicDownload?> getByKey(String uniqueKey);

  /// 批量按 uniqueKey 取行（`IN` 分块，避免 SQLite 变量上限）。
  Future<List<UnifiedComicDownload>> getByKeys(List<String> uniqueKeys);

  /// 只取 `chapters`（阅读器 worker 用；大字段分开取可少一半 JSON 往返）。
  Future<String?> getChaptersJson(String uniqueKey);

  /// 只取 `detailJson`（chapters 无图片时兜底，或历史页解析 ComicInfo）。
  Future<String?> getDetailJson(String uniqueKey);

  /// 章节角标用：一次取回 `chapters`/`detailJson` 两个大字段。
  Future<({String chapters, String detailJson})?> getChapterPayload(
    String uniqueKey,
  );

  /// 书架用轻量行：不读 `chapters`/`detailJson`（章节含全部图片信息，量很大）。
  Future<List<UnifiedComicDownload>> getShelfByKeys(List<String> uniqueKeys);

  /// 按 comicId 取第一条下载记录（用于来源不一致时的兜底查找）。
  Future<UnifiedComicDownload?> getFirstByComicId(String comicId);

  Future<List<UnifiedComicDownload>> getAll();

  /// 按来源取 uniqueKey（删除插件清理用，只读键不解码整行）。
  Future<List<String>> listKeysBySource(String source);

  Future<List<UnifiedComicDownload>> listActive();

  Future<int> count();

  Future<int> put(UnifiedComicDownload value);

  Future<List<int>> putMany(List<UnifiedComicDownload> values);

  Future<int> removeById(int id);

  Future<int> removeAll();
}

class SqliteUnifiedComicDownloadRepository
    implements UnifiedComicDownloadRepository {
  final BreezeDatabase db;

  const SqliteUnifiedComicDownloadRepository(this.db);

  static const String table = UnifiedComicDownloadRepository.table;

  @override
  Future<UnifiedComicDownload?> getById(int id) async => decodeRecordJson(
    await rust.dbDownloadsGetById(handle: db.activeHandle, id: id),
    UnifiedComicDownload.fromJson,
  );

  @override
  Future<UnifiedComicDownload?> getByKey(String uniqueKey) async =>
      decodeRecordJson(
        await rust.dbDownloadsGetByKey(
          handle: db.activeHandle,
          uniqueKey: uniqueKey,
        ),
        UnifiedComicDownload.fromJson,
      );

  @override
  Future<List<UnifiedComicDownload>> getByKeys(List<String> uniqueKeys) async =>
      decodeRecordsJson(
        await rust.dbDownloadsGetByKeys(
          handle: db.activeHandle,
          uniqueKeys: uniqueKeys,
        ),
        UnifiedComicDownload.fromJson,
      );

  @override
  Future<String?> getChaptersJson(String uniqueKey) =>
      rust.dbDownloadsGetChaptersJson(
        handle: db.activeHandle,
        uniqueKey: uniqueKey,
      );

  @override
  Future<String?> getDetailJson(String uniqueKey) => rust
      .dbDownloadsGetDetailJson(handle: db.activeHandle, uniqueKey: uniqueKey);

  @override
  Future<({String chapters, String detailJson})?> getChapterPayload(
    String uniqueKey,
  ) async {
    final json = await rust.dbDownloadsGetChapterPayload(
      handle: db.activeHandle,
      uniqueKey: uniqueKey,
    );
    if (json == null) return null;
    final payload = decodeJsonObject(json);
    return (
      chapters: '${payload['chapters'] ?? ''}',
      detailJson: '${payload['detailJson'] ?? ''}',
    );
  }

  @override
  Future<List<UnifiedComicDownload>> getShelfByKeys(
    List<String> uniqueKeys,
  ) async => decodeRecordsJson(
    await rust.dbDownloadsGetShelfByKeys(
      handle: db.activeHandle,
      uniqueKeys: uniqueKeys,
    ),
    UnifiedComicDownload.fromJson,
  );

  @override
  Future<UnifiedComicDownload?> getFirstByComicId(String comicId) async =>
      decodeRecordJson(
        await rust.dbDownloadsGetFirstByComicId(
          handle: db.activeHandle,
          comicId: comicId,
        ),
        UnifiedComicDownload.fromJson,
      );

  @override
  Future<List<UnifiedComicDownload>> getAll() async => decodeRecordsJson(
    await rust.dbDownloadsGetAll(handle: db.activeHandle),
    UnifiedComicDownload.fromJson,
  );

  @override
  Future<List<String>> listKeysBySource(String source) =>
      rust.dbDownloadsListKeysBySource(handle: db.activeHandle, source: source);

  @override
  Future<List<UnifiedComicDownload>> listActive() async => decodeRecordsJson(
    await rust.dbDownloadsListActive(handle: db.activeHandle),
    UnifiedComicDownload.fromJson,
  );

  @override
  Future<int> count() => rust.dbDownloadsCount(handle: db.activeHandle);

  @override
  Future<int> put(UnifiedComicDownload value) async {
    final id = await rust.dbDownloadsPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<UnifiedComicDownload> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbDownloadsPutMany(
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
      rust.dbDownloadsRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeAll() => rust.dbDownloadsRemoveAll(handle: db.activeHandle);
}
