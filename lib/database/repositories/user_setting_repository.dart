import 'dart:convert';

import 'package:zephyr/database/db.dart';
import 'package:zephyr/database/repo_json.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/src/rust/api/database.dart' as rust;

/// 全局设置仓库：`UserSetting` 恒为单行（id = 1）。
///
/// SQL 与 JSON 形状还原都在 Rust（`breeze_core::db::repos::user_settings`）。
abstract interface class UserSettingRepository {
  Future<UserSetting?> get();

  Future<UserSetting> getOrCreate();

  Future<void> put(UserSetting setting);

  Future<String?> getGlobalSettingData();

  Future<void> putGlobalSettingData(String data);
}

class SqliteUserSettingRepository implements UserSettingRepository {
  final BreezeDatabase db;
  Future<void> _writeChain = Future<void>.value();

  SqliteUserSettingRepository(this.db);

  /// 串行化非事务写入：设置页可能连续保存，后写必须覆盖先写。
  Future<T> _enqueueWrite<T>(Future<T> Function() action) {
    final next = _writeChain.then((_) => action());
    _writeChain = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  @override
  Future<UserSetting?> get() async => decodeRecordJson(
    await rust.dbUserSettingsGet(handle: db.activeHandle),
    UserSetting.fromJson,
  );

  @override
  Future<UserSetting> getOrCreate() async {
    final existing = await get();
    if (existing != null) return existing;
    final setting = UserSetting();
    await put(setting);
    return setting;
  }

  @override
  Future<void> put(UserSetting setting) {
    if (db.inTransaction) return _doPut(setting);
    return _enqueueWrite(() => _doPut(setting));
  }

  Future<void> _doPut(UserSetting setting) => rust.dbUserSettingsPut(
    handle: db.activeHandle,
    recordJson: jsonEncode(setting.toJson()),
  );

  @override
  Future<String?> getGlobalSettingData() =>
      rust.dbUserSettingsGetGlobalData(handle: db.activeHandle);

  @override
  Future<void> putGlobalSettingData(String data) {
    if (db.inTransaction) return _doPutGlobalSettingData(data);
    return _enqueueWrite(() => _doPutGlobalSettingData(data));
  }

  Future<void> _doPutGlobalSettingData(String data) =>
      rust.dbUserSettingsPutGlobalData(handle: db.activeHandle, data: data);
}
