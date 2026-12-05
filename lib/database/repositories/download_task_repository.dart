import 'package:zephyr/object_box/model.dart';

export 'package:zephyr/database/repositories/download_task_repository_impl_io.dart'
    if (dart.library.js_interop) 'package:zephyr/database/repositories/repository_impl_stub.dart';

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
