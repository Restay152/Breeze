/// `breeze-server` 的插件相关 DTO 与用户数据集合名。
///
/// 单独成文件是为了让 `breeze_server_client.dart` 只保留请求管线，
/// 纯数据类在 Web（`dart2wasm`）与原生平台都能直接复用。
library;

import 'dart:convert';
import 'dart:typed_data';

/// 用户数据集合名（九张表共用一对端点，见 `breeze-server/README.md`）。
abstract final class ServerCollections {
  const ServerCollections._();

  static const String favorites = 'favorites';
  static const String histories = 'histories';
  static const String folders = 'folders';
  static const String links = 'links';
  static const String follows = 'follows';
  static const String readPreferences = 'read-preferences';
  static const String readChapters = 'read-chapters';
  static const String searchBookmarks = 'search-bookmarks';
  static const String settings = 'settings';
}

/// 服务端插件元数据（`GET /api/v1/plugins` 的 `items[]`，不含脚本正文）。
class ServerPluginInfo {
  const ServerPluginInfo({
    required this.id,
    required this.uuid,
    required this.name,
    required this.version,
    required this.isEnabled,
    required this.isDeleted,
    required this.debug,
    required this.debugUrl,
    required this.sortOrder,
    required this.insertedAtMs,
    required this.updatedAtMs,
    required this.lastLoadSuccess,
    required this.lastLoadError,
    required this.info,
    required this.scriptRevision,
    required this.scriptUpdatedAtMs,
    required this.hasScript,
  });

  final int id;
  final String uuid;
  final String name;
  final String version;
  final bool isEnabled;
  final bool isDeleted;
  final bool debug;
  final String? debugUrl;
  final int? sortOrder;
  final int insertedAtMs;
  final int updatedAtMs;
  final bool lastLoadSuccess;
  final String? lastLoadError;

  /// 插件 `getInfo` 返回的原始 JSON。
  final Map<String, dynamic> info;
  final String scriptRevision;
  final int scriptUpdatedAtMs;
  final bool hasScript;

  String get infoJson => jsonEncode(info);

  factory ServerPluginInfo.fromJson(Map<String, dynamic> json) {
    final info = json['info'];
    return ServerPluginInfo(
      id: _int(json['id']),
      uuid: _string(json['uuid']),
      name: _string(json['name']),
      version: _string(json['version']),
      isEnabled: _bool(json['isEnabled']),
      isDeleted: _bool(json['isDeleted']),
      debug: _bool(json['debug']),
      debugUrl: json['debugUrl']?.toString(),
      sortOrder: json['sortOrder'] == null ? null : _int(json['sortOrder']),
      insertedAtMs: _int(json['insertedAt']),
      updatedAtMs: _int(json['updatedAt']),
      lastLoadSuccess: _bool(json['lastLoadSuccess']),
      lastLoadError: json['lastLoadError']?.toString(),
      info: info is Map ? Map<String, dynamic>.from(info) : const {},
      scriptRevision: _string(json['scriptRevision']),
      scriptUpdatedAtMs: _int(json['scriptUpdatedAt']),
      hasScript: _bool(json['hasScript']),
    );
  }
}

/// 插件调用结果。
///
/// JSON 返回值时 [bytes] 是 `data` 的 UTF-8 JSON 编码（与 FRB 的
/// `QjsCallResult.bytes` 语义一致）；二进制返回值时是原始字节。
class ServerPluginCallResult {
  const ServerPluginCallResult({required this.source, required this.bytes});

  final String source;
  final Uint8List bytes;
}

/// 把插件的 `argsJson` 解析成请求体里的 `args` 字段。
///
/// 解析失败时退化成空对象：服务端只关心结构，坏 JSON 交给插件侧报错。
Object? decodePluginArgs(String argsJson) {
  final text = argsJson.trim();
  if (text.isEmpty) return const <String, dynamic>{};
  try {
    return jsonDecode(text);
  } catch (_) {
    return const <String, dynamic>{};
  }
}

String _string(Object? value) => value?.toString() ?? '';

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool _bool(Object? value) {
  if (value is bool) return value;
  final text = value?.toString().toLowerCase();
  return text == 'true' || text == '1';
}
