import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 旧 Bika/Jm 表只用于 v1→v2 迁移和数据备份恢复，不再参与新业务。
abstract interface class LegacyComicRepository {
  Future<List<BikaComicHistory>> listBikaHistories();

  Future<List<BikaComicDownload>> listBikaDownloads();

  Future<List<JmFavorite>> listJmFavorites();

  Future<List<JmHistory>> listJmHistories();

  Future<List<JmDownload>> listJmDownloads();

  Future<int> clearBikaHistories();

  Future<int> clearBikaDownloads();

  Future<int> clearJmFavorites();

  Future<int> clearJmHistories();

  Future<int> clearJmDownloads();

  Future<int> restoreBikaHistories(List<Map<String, dynamic>> rows);

  Future<int> restoreBikaDownloads(List<Map<String, dynamic>> rows);

  Future<int> restoreJmFavorites(List<Map<String, dynamic>> rows);

  Future<int> restoreJmHistories(List<Map<String, dynamic>> rows);

  Future<int> restoreJmDownloads(List<Map<String, dynamic>> rows);
}

class SqliteLegacyComicRepository implements LegacyComicRepository {
  final BreezeDatabase db;

  const SqliteLegacyComicRepository(this.db);

  @override
  Future<List<BikaComicHistory>> listBikaHistories() async => decodeRecordsJson(
    await rust.dbLegacyListBikaHistories(handle: db.activeHandle),
    BikaComicHistory.fromJson,
  );

  @override
  Future<List<BikaComicDownload>> listBikaDownloads() async =>
      decodeRecordsJson(
        await rust.dbLegacyListBikaDownloads(handle: db.activeHandle),
        BikaComicDownload.fromJson,
      );

  @override
  Future<List<JmFavorite>> listJmFavorites() async => decodeRecordsJson(
    await rust.dbLegacyListJmFavorites(handle: db.activeHandle),
    JmFavorite.fromJson,
  );

  @override
  Future<List<JmHistory>> listJmHistories() async => decodeRecordsJson(
    await rust.dbLegacyListJmHistories(handle: db.activeHandle),
    JmHistory.fromJson,
  );

  @override
  Future<List<JmDownload>> listJmDownloads() async => decodeRecordsJson(
    await rust.dbLegacyListJmDownloads(handle: db.activeHandle),
    JmDownload.fromJson,
  );

  @override
  Future<int> clearBikaHistories() =>
      rust.dbLegacyClearBikaHistories(handle: db.activeHandle);

  @override
  Future<int> clearBikaDownloads() =>
      rust.dbLegacyClearBikaDownloads(handle: db.activeHandle);

  @override
  Future<int> clearJmFavorites() =>
      rust.dbLegacyClearJmFavorites(handle: db.activeHandle);

  @override
  Future<int> clearJmHistories() =>
      rust.dbLegacyClearJmHistories(handle: db.activeHandle);

  @override
  Future<int> clearJmDownloads() =>
      rust.dbLegacyClearJmDownloads(handle: db.activeHandle);

  // ==================== 备份恢复（旧 Bika/Jm 表） ====================

  /// 从备份 JSON 恢复旧 Bika 历史表，返回写入行数。
  @override
  Future<int> restoreBikaHistories(List<Map<String, dynamic>> rows) =>
      rust.dbLegacyRestoreBikaHistories(
        handle: db.activeHandle,
        recordsJson: jsonEncode(rows),
      );

  @override
  Future<int> restoreBikaDownloads(List<Map<String, dynamic>> rows) =>
      rust.dbLegacyRestoreBikaDownloads(
        handle: db.activeHandle,
        recordsJson: jsonEncode(rows),
      );

  @override
  Future<int> restoreJmFavorites(List<Map<String, dynamic>> rows) =>
      rust.dbLegacyRestoreJmFavorites(
        handle: db.activeHandle,
        recordsJson: jsonEncode(rows),
      );

  @override
  Future<int> restoreJmHistories(List<Map<String, dynamic>> rows) =>
      rust.dbLegacyRestoreJmHistories(
        handle: db.activeHandle,
        recordsJson: jsonEncode(rows),
      );

  @override
  Future<int> restoreJmDownloads(List<Map<String, dynamic>> rows) =>
      rust.dbLegacyRestoreJmDownloads(
        handle: db.activeHandle,
        recordsJson: jsonEncode(rows),
      );
}
