import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 漫画文件夹仓库（收藏/历史/下载三套目录树共用一张表）。
abstract interface class ComicFolderRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'ComicFolder';

  Future<ComicFolder?> getById(int id);

  Future<ComicFolder?> getByUniqueKey(String uniqueKey);

  Future<ComicFolder?> getBySyncId(String syncId);

  Future<List<ComicFolder>> getAll();

  Future<List<ComicFolder>> listByType(
    String typeData, {
    bool ascending = true,
  });

  Future<List<ComicFolder>> listChildren(
    String? parentSyncId,
    String typeData, {
    bool ascending = true,
  });

  /// 某类型下所有未软删除的文件夹，按 createdAt 排序。
  Future<List<ComicFolder>> listActiveByType(
    String typeData, {
    bool ascending = false,
  });

  /// 某路径下未软删除的直接子文件夹，按 createdAt 排序。
  Future<List<ComicFolder>> listActiveChildren(
    String? parentSyncId,
    String typeData, {
    bool ascending = false,
  });

  Future<List<ComicFolder>> listBySyncIds(List<String> syncIds);

  Future<int> count();

  Future<int> put(ComicFolder value);

  Future<List<int>> putMany(List<ComicFolder> values);

  Future<int> removeById(int id);

  Future<int> removeByType(String typeData);

  Future<int> removeAll();
}

class SqliteComicFolderRepository implements ComicFolderRepository {
  final BreezeDatabase db;

  const SqliteComicFolderRepository(this.db);

  static const String table = ComicFolderRepository.table;

  @override
  Future<ComicFolder?> getById(int id) async => decodeRecordJson(
    await rust.dbFoldersGetById(handle: db.activeHandle, id: id),
    ComicFolder.fromJson,
  );

  @override
  Future<ComicFolder?> getByUniqueKey(String uniqueKey) async =>
      decodeRecordJson(
        await rust.dbFoldersGetByUniqueKey(
          handle: db.activeHandle,
          uniqueKey: uniqueKey,
        ),
        ComicFolder.fromJson,
      );

  @override
  Future<ComicFolder?> getBySyncId(String syncId) async => decodeRecordJson(
    await rust.dbFoldersGetBySyncId(handle: db.activeHandle, syncId: syncId),
    ComicFolder.fromJson,
  );

  @override
  Future<List<ComicFolder>> getAll() async => decodeRecordsJson(
    await rust.dbFoldersGetAll(handle: db.activeHandle),
    ComicFolder.fromJson,
  );

  @override
  Future<List<ComicFolder>> listByType(
    String typeData, {
    bool ascending = true,
  }) async => decodeRecordsJson(
    await rust.dbFoldersListByType(
      handle: db.activeHandle,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicFolder.fromJson,
  );

  @override
  Future<List<ComicFolder>> listChildren(
    String? parentSyncId,
    String typeData, {
    bool ascending = true,
  }) async => decodeRecordsJson(
    await rust.dbFoldersListChildren(
      handle: db.activeHandle,
      parentSyncId: parentSyncId,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicFolder.fromJson,
  );

  @override
  Future<List<ComicFolder>> listActiveByType(
    String typeData, {
    bool ascending = false,
  }) async => decodeRecordsJson(
    await rust.dbFoldersListActiveByType(
      handle: db.activeHandle,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicFolder.fromJson,
  );

  @override
  Future<List<ComicFolder>> listActiveChildren(
    String? parentSyncId,
    String typeData, {
    bool ascending = false,
  }) async => decodeRecordsJson(
    await rust.dbFoldersListActiveChildren(
      handle: db.activeHandle,
      parentSyncId: parentSyncId,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicFolder.fromJson,
  );

  @override
  Future<List<ComicFolder>> listBySyncIds(List<String> syncIds) async =>
      decodeRecordsJson(
        await rust.dbFoldersListBySyncIds(
          handle: db.activeHandle,
          syncIds: syncIds,
        ),
        ComicFolder.fromJson,
      );

  @override
  Future<int> count() => rust.dbFoldersCount(handle: db.activeHandle);

  @override
  Future<int> put(ComicFolder value) async {
    final id = await rust.dbFoldersPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<ComicFolder> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbFoldersPutMany(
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
      rust.dbFoldersRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeByType(String typeData) =>
      rust.dbFoldersRemoveByType(handle: db.activeHandle, typeData: typeData);

  @override
  Future<int> removeAll() => rust.dbFoldersRemoveAll(handle: db.activeHandle);
}

/// 漫画链接仓库：把漫画挂进收藏/历史/下载文件夹。
abstract interface class ComicLinkRepository {
  /// 数据表名（表变更流按它过滤）。
  static const String table = 'ComicLink';

  Future<ComicLink?> getById(int id);

  Future<ComicLink?> getByUniqueKey(String uniqueKey);

  Future<List<ComicLink>> getAll();

  Future<List<ComicLink>> listByType(String typeData, {bool ascending = true});

  Future<List<ComicLink>> listByFolder(
    String? folderSyncId,
    String typeData, {
    bool ascending = true,
  });

  /// 某类型下全部未软删除的链接，按 createdAt 排序。
  Future<List<ComicLink>> listActiveByType(
    String typeData, {
    bool ascending = false,
  });

  /// 某路径下未软删除的链接，按 createdAt 排序。
  Future<List<ComicLink>> listActiveByFolder(
    String? folderSyncId,
    String typeData, {
    bool ascending = false,
  });

  /// 书架分页查询：按目录与排序取一页未软删除的链接。
  Future<List<ComicLink>> listShelfLinks({
    required String typeData,
    String? folderSyncId,
    bool allFolders = false,
    String sort = 'dd',
    int offset = 0,
    int limit = 200,
  });

  /// 各文件夹下未软删除链接数，键为文件夹 syncId（空串表示根目录）。
  Future<Map<String, int>> countActiveByFolder(
    String typeData, {
    List<String> sources = const <String>[],
  });

  /// 每个文件夹下最新加入的未删除漫画链接，用于文件夹自动封面。
  Future<Map<String, String>> latestComicKeyByFolder(
    String typeData, {
    List<String> sources = const <String>[],
  });

  /// 漫画在某类型下未软删除的全部链接（含根目录）。
  Future<List<ComicLink>> listActiveByComic(
    String comicUniqueKey,
    String typeData,
  );

  Future<List<ComicLink>> listByComic(
    String comicUniqueKey, {
    String? typeData,
  });

  Future<List<ComicLink>> listByFolderSyncIds(
    List<String> syncIds, {
    String? typeData,
  });

  Future<int> count();

  Future<int> put(ComicLink value);

  Future<List<int>> putMany(List<ComicLink> values);

  Future<int> removeById(int id);

  Future<int> removeByType(String typeData);

  Future<int> removeAll();
}

class SqliteComicLinkRepository implements ComicLinkRepository {
  final BreezeDatabase db;

  const SqliteComicLinkRepository(this.db);

  static const String table = ComicLinkRepository.table;

  @override
  Future<ComicLink?> getById(int id) async => decodeRecordJson(
    await rust.dbLinksGetById(handle: db.activeHandle, id: id),
    ComicLink.fromJson,
  );

  @override
  Future<ComicLink?> getByUniqueKey(String uniqueKey) async => decodeRecordJson(
    await rust.dbLinksGetByUniqueKey(
      handle: db.activeHandle,
      uniqueKey: uniqueKey,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> getAll() async => decodeRecordsJson(
    await rust.dbLinksGetAll(handle: db.activeHandle),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listByType(
    String typeData, {
    bool ascending = true,
  }) async => decodeRecordsJson(
    await rust.dbLinksListByType(
      handle: db.activeHandle,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listByFolder(
    String? folderSyncId,
    String typeData, {
    bool ascending = true,
  }) async => decodeRecordsJson(
    await rust.dbLinksListByFolder(
      handle: db.activeHandle,
      folderSyncId: folderSyncId,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listActiveByType(
    String typeData, {
    bool ascending = false,
  }) async => decodeRecordsJson(
    await rust.dbLinksListActiveByType(
      handle: db.activeHandle,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listActiveByFolder(
    String? folderSyncId,
    String typeData, {
    bool ascending = false,
  }) async => decodeRecordsJson(
    await rust.dbLinksListActiveByFolder(
      handle: db.activeHandle,
      folderSyncId: folderSyncId,
      typeData: typeData,
      ascending: ascending,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listShelfLinks({
    required String typeData,
    String? folderSyncId,
    bool allFolders = false,
    String sort = 'dd',
    int offset = 0,
    int limit = 200,
  }) async => decodeRecordsJson(
    await rust.dbLinksListShelfLinks(
      handle: db.activeHandle,
      typeData: typeData,
      folderSyncId: folderSyncId,
      allFolders: allFolders,
      sort: sort,
      offset: offset,
      limit: limit,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<Map<String, int>> countActiveByFolder(
    String typeData, {
    List<String> sources = const <String>[],
  }) async => decodeIntMapJson(
    await rust.dbLinksCountActiveByFolder(
      handle: db.activeHandle,
      typeData: typeData,
      sources: sources,
    ),
  );

  @override
  Future<Map<String, String>> latestComicKeyByFolder(
    String typeData, {
    List<String> sources = const <String>[],
  }) async => decodeStringMapJson(
    await rust.dbLinksLatestComicKeyByFolder(
      handle: db.activeHandle,
      typeData: typeData,
      sources: sources,
    ),
  );

  @override
  Future<List<ComicLink>> listActiveByComic(
    String comicUniqueKey,
    String typeData,
  ) async => decodeRecordsJson(
    await rust.dbLinksListActiveByComic(
      handle: db.activeHandle,
      comicUniqueKey: comicUniqueKey,
      typeData: typeData,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listByComic(
    String comicUniqueKey, {
    String? typeData,
  }) async => decodeRecordsJson(
    await rust.dbLinksListByComic(
      handle: db.activeHandle,
      comicUniqueKey: comicUniqueKey,
      typeData: typeData,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<List<ComicLink>> listByFolderSyncIds(
    List<String> syncIds, {
    String? typeData,
  }) async => decodeRecordsJson(
    await rust.dbLinksListByFolderSyncIds(
      handle: db.activeHandle,
      syncIds: syncIds,
      typeData: typeData,
    ),
    ComicLink.fromJson,
  );

  @override
  Future<int> count() => rust.dbLinksCount(handle: db.activeHandle);

  @override
  Future<int> put(ComicLink value) async {
    final id = await rust.dbLinksPut(
      handle: db.activeHandle,
      recordJson: jsonEncode(value.toJson()),
    );
    value.id = id;
    return id;
  }

  @override
  Future<List<int>> putMany(List<ComicLink> values) async {
    if (values.isEmpty) return const <int>[];
    final ids = await rust.dbLinksPutMany(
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
      rust.dbLinksRemoveById(handle: db.activeHandle, id: id);

  @override
  Future<int> removeByType(String typeData) =>
      rust.dbLinksRemoveByType(handle: db.activeHandle, typeData: typeData);

  @override
  Future<int> removeAll() => rust.dbLinksRemoveAll(handle: db.activeHandle);
}
