/// Web 瘦客户端的服务器连接引导。
///
/// 启动时按下面的顺序决定 `serverUrl`：
/// 1. `SharedPreferences` 里保存的地址（用户在设置页填过）；
/// 2. `Uri.base.origin`（页面由 `breeze-server --web-dir` 提供时的同源地址）；
/// 3. 都不可用时抛 [RemoteServerUnavailable]，由 `main.dart` 的 Web 分支展示
///    服务器设置页，让用户手动填写，而不是让启动直接崩掉。
///
/// 只依赖 `package:http` / `shared_preferences` / `Uri`，不引入 `dart:io`。
library;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:zephyr/network/server/breeze_server_client.dart';
import 'package:zephyr/network/server/server_endpoint.dart';

/// `SharedPreferences` 中保存服务器地址的键。
const String kServerUrlPreferenceKey = 'breeze_server_url';

/// 一次引导的结果：地址 + 一次性客户端（仅用于探活）。
class ServerEndpointResolution {
  const ServerEndpointResolution({required this.baseUrl, required this.health});

  /// 已规范化、探活成功的服务器地址。
  final String baseUrl;

  /// 探活时拿到的健康信息。
  final BreezeServerHealth health;
}

/// 服务器不可用（没配置 / 地址无效 / 连不上）。
class RemoteServerUnavailable implements Exception {
  const RemoteServerUnavailable(this.message, {this.baseUrl = ''});

  final String message;
  final String baseUrl;

  @override
  String toString() => 'RemoteServerUnavailable: $message';
}

/// 读取已保存的服务器地址（空串表示没配置过）。
Future<String> readSavedServerUrl() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return normalizeServerUrl(prefs.getString(kServerUrlPreferenceKey) ?? '');
  } catch (_) {
    return '';
  }
}

/// 保存服务器地址（供设置页 / 设置对话框使用）。
Future<void> saveServerUrl(String raw) async {
  final normalized = normalizeServerUrl(raw);
  final prefs = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await prefs.remove(kServerUrlPreferenceKey);
    return;
  }
  await prefs.setString(kServerUrlPreferenceKey, normalized);
}

/// 当前页面的同源地址（`http://host:port`）。
///
/// 只有 http/https 页面才有同源地址：`Uri.origin` 对其他 scheme（例如本地
/// 调试用的 `file://`）会抛 [StateError]，因此这里先判 scheme，拿不到就返回
/// 空串，让调用方继续走「已保存地址 → 引导页」的降级路径。
String sameOriginServerUrl() {
  final base = Uri.base;
  if (base.scheme != 'http' && base.scheme != 'https') return '';
  if (base.host.isEmpty) return '';
  return normalizeServerUrl(base.origin);
}

/// 按「已保存地址 → 同源地址」的顺序探活，返回第一个可用的地址。
///
/// [clientFactory] 供测试注入；[healthTimeout] 控制单次探活的超时，
/// 避免 Web 启动被一个不可达地址卡住。
Future<ServerEndpointResolution> resolveServerEndpoint({
  BreezeServerClient Function(String baseUrl)? clientFactory,
  Duration healthTimeout = const Duration(seconds: 4),
  String? overrideUrl,
}) async {
  final candidates = <String>[];
  void addCandidate(String raw) {
    final normalized = normalizeServerUrl(raw);
    if (normalized.isEmpty || candidates.contains(normalized)) return;
    candidates.add(normalized);
  }

  addCandidate(overrideUrl ?? '');
  addCandidate(await readSavedServerUrl());
  addCandidate(sameOriginServerUrl());

  if (candidates.isEmpty) {
    throw const RemoteServerUnavailable('没有可用的服务端地址');
  }

  final failures = <String>[];
  for (final candidate in candidates) {
    final client =
        clientFactory?.call(candidate) ??
        BreezeServerClient(baseUrl: candidate, requestTimeout: healthTimeout);
    final ownsClient = clientFactory == null;
    try {
      final health = await client.health();
      if (!health.isOk) {
        failures.add('$candidate → status=${health.status}');
        continue;
      }
      return ServerEndpointResolution(baseUrl: candidate, health: health);
    } catch (error) {
      failures.add('$candidate → $error');
    } finally {
      if (ownsClient) client.close();
    }
  }

  throw RemoteServerUnavailable(
    '无法连接 breeze-server（已尝试：${failures.join('; ')}）',
    baseUrl: candidates.first,
  );
}
