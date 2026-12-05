import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 一次被 fake 服务端收到的请求。
class RecordedRequest {
  RecordedRequest({required this.request, required this.body});

  final http.Request request;
  final String body;

  /// 不含查询串的路径（已解码）。
  String get path => Uri.decodeComponent(request.url.path);
}

/// 用 `MockClient` 冒充 `breeze-server` 的最小实现。
///
/// 覆盖 Web 瘦客户端真正用到的端点：
/// - `GET /api/v1/health`
/// - `GET|PUT /api/v1/runtime/network`（运行时网络配置，PUT 按字段合并）
/// - `GET|PUT|DELETE /api/v1/{collection}[/{key}]`
/// - `GET|PUT /api/v1/plugins/{uuid}/config`
/// - `POST /api/v1/plugins/{uuid}/call`
///
/// 集合数据存在内存里，PUT 之后 GET 能读回来，方便测试仓库的读写往返。
class FakeBreezeServer {
  /// 集合名 → (唯一键 → 行)。
  final Map<String, Map<String, Map<String, dynamic>>> collections =
      <String, Map<String, Map<String, dynamic>>>{};

  /// 插件配置：uuid → config。
  final Map<String, Map<String, dynamic>> pluginConfigs =
      <String, Map<String, dynamic>>{};

  final List<RecordedRequest> requests = <RecordedRequest>[];

  /// 运行时网络配置（`/api/v1/runtime/network`）；PUT 只覆盖出现的字段。
  Map<String, dynamic> network = <String, dynamic>{
    'proxy': '',
    'socks5Proxy': '',
    'dohEnabled': false,
    'dohProviders': <String>[],
    'tlsVerify': false,
    'allowPrivateNetwork': true,
    'requestsBlocked': false,
  };

  /// 自定义健康检查响应；默认返回 ok + schema 3。
  http.Response Function()? onHealth;

  /// 自定义插件调用响应；默认返回 `{"data": ...}`。
  http.Response Function(RecordedRequest recorded)? onPluginCall;

  /// 置为 true 后所有请求都返回 500，用来测失败分支。
  bool failEverything = false;

  http.Client get client => MockClient((request) async {
    final body = request.body;
    final recorded = RecordedRequest(request: request, body: body);
    requests.add(recorded);

    if (failEverything) {
      return _error(500, 'boom');
    }

    final path = recorded.path;
    if (path == '/api/v1/health') {
      return onHealth?.call() ?? _ok(_health());
    }
    if (path == '/api/v1/runtime/network') {
      if (request.method == 'PUT') {
        final decoded = jsonDecode(body);
        if (decoded is! Map) return _error(400, 'body must be object');
        network = <String, dynamic>{
          ...network,
          ...decoded.cast<String, dynamic>(),
        };
      }
      return _ok(<String, dynamic>{'network': network});
    }
    if (path == '/api/v1/plugins' && request.method == 'GET') {
      return _ok(<String, dynamic>{'items': const <Object>[]});
    }
    if (path == '/api/v1/downloads/comics' && request.method == 'GET') {
      return _ok(<String, dynamic>{'items': const <Object>[]});
    }

    final pluginCall = RegExp(r'^/api/v1/plugins/([^/]+)/call$')
        .firstMatch(path);
    if (pluginCall != null && request.method == 'POST') {
      return onPluginCall?.call(recorded) ??
          _ok(<String, dynamic>{'data': const <String, Object?>{}});
    }

    final pluginConfig = RegExp(r'^/api/v1/plugins/([^/]+)/config$')
        .firstMatch(path);
    if (pluginConfig != null) {
      final uuid = pluginConfig.group(1)!;
      if (request.method == 'GET') {
        return _ok(<String, dynamic>{
          'config': pluginConfigs[uuid] ?? const <String, Object?>{},
        });
      }
      if (request.method == 'PUT') {
        final decoded = jsonDecode(body);
        final config = (decoded is Map ? decoded['config'] : null) is Map
            ? Map<String, dynamic>.from(decoded['config'] as Map)
            : <String, dynamic>{};
        pluginConfigs[uuid] = config;
        return _ok(<String, dynamic>{'config': config});
      }
    }

    final itemMatch = RegExp(r'^/api/v1/([^/]+)/(.+)$').firstMatch(path);
    if (itemMatch != null) {
      final collection = itemMatch.group(1)!;
      final key = itemMatch.group(2)!;
      final bucket = collections.putIfAbsent(
        collection,
        () => <String, Map<String, dynamic>>{},
      );
      switch (request.method) {
        case 'GET':
          final item = bucket[key];
          if (item == null) return _error(404, 'not found');
          return _ok(<String, dynamic>{'item': item});
        case 'PUT':
          final created = !bucket.containsKey(key);
          final decoded = jsonDecode(body);
          if (decoded is! Map) return _error(400, 'body must be object');
          bucket[key] = Map<String, dynamic>.from(decoded);
          return _ok(<String, dynamic>{
            'item': bucket[key],
          }, status: created ? 201 : 200);
        case 'DELETE':
          if (bucket.remove(key) == null) return _error(404, 'not found');
          return _ok(<String, dynamic>{});
      }
    }

    final listMatch = RegExp(r'^/api/v1/([^/]+)$').firstMatch(path);
    if (listMatch != null && request.method == 'GET') {
      final collection = listMatch.group(1)!;
      final bucket =
          collections[collection] ?? const <String, Map<String, dynamic>>{};
      return _ok(<String, dynamic>{'items': bucket.values.toList()});
    }

    return _error(404, 'no route: $path');
  });

  Map<String, dynamic> _health() => <String, dynamic>{
    'status': 'ok',
    'version': '0.1.0',
    'schemaVersion': 3,
    'uptimeSecs': 1,
    'dataDir': '/data',
    'downloadsRoot': '/data/downloads',
  };

  static http.Response _ok(Object body, {int status = 200}) => http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json'},
  );

  static http.Response _error(int code, String message) => http.Response(
    jsonEncode(<String, dynamic>{
      'error': <String, dynamic>{'code': code, 'message': message},
    }),
    code,
    headers: <String, String>{'content-type': 'application/json'},
  );
}

/// JSON 响应（`content-type: application/json`）。
http.Response httpJsonResponse(Object body, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: <String, String>{'content-type': 'application/json'},
    );

/// 二进制响应（`content-type: application/octet-stream`），用于测图片/字节透传。
http.Response httpBytesResponse(List<int> body, {int status = 200}) =>
    http.Response.bytes(
      body,
      status,
      headers: <String, String>{'content-type': 'application/octet-stream'},
    );
