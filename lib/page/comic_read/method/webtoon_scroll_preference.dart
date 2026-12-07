import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 条漫手动滑动限速配置（仅保存在本机 SharedPreferences，不进 SQLite/同步）。
@immutable
class WebtoonScrollConfig {
  final bool limitEnabled;
  final int speedPercent;

  const WebtoonScrollConfig({
    this.limitEnabled = false,
    this.speedPercent = WebtoonScrollPreference.defaultSpeedPercent,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is WebtoonScrollConfig &&
            other.limitEnabled == limitEnabled &&
            other.speedPercent == speedPercent);
  }

  @override
  int get hashCode => Object.hash(limitEnabled, speedPercent);
}

/// 条漫手动滑动限速的本机持久化。
///
/// 仅本机 UI 偏好，存 `SharedPreferences`，不进 SQLite 全局设置，也不参与同步/导出。
class WebtoonScrollPreference {
  WebtoonScrollPreference._();

  static const String _limitEnabledKey = 'webtoon_scroll_limit_enabled';
  static const String _speedPercentKey = 'webtoon_scroll_speed_percent';

  static const int minSpeedPercent = 10;
  static const int maxSpeedPercent = 100;
  static const int defaultSpeedPercent = 50;

  static final ValueNotifier<WebtoonScrollConfig> config =
      ValueNotifier<WebtoonScrollConfig>(const WebtoonScrollConfig());

  static Future<void>? _loading;

  static int normalizeSpeedPercent(int value) =>
      value.clamp(minSpeedPercent, maxSpeedPercent);

  static Future<void> ensureLoaded() => _loading ??= _load();

  @visibleForTesting
  static void resetForTest() {
    _loading = null;
    config.value = const WebtoonScrollConfig();
  }

  static Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final limitEnabled = prefs.getBool(_limitEnabledKey) ?? false;
    final rawPercent = prefs.getInt(_speedPercentKey) ?? defaultSpeedPercent;
    config.value = WebtoonScrollConfig(
      limitEnabled: limitEnabled,
      speedPercent: normalizeSpeedPercent(rawPercent),
    );
  }

  static Future<void> save({bool? limitEnabled, int? speedPercent}) async {
    final current = config.value;
    final next = WebtoonScrollConfig(
      limitEnabled: limitEnabled ?? current.limitEnabled,
      speedPercent: speedPercent != null
          ? normalizeSpeedPercent(speedPercent)
          : current.speedPercent,
    );
    config.value = next;
    _loading ??= Future<void>.value();

    final prefs = await SharedPreferences.getInstance();
    if (limitEnabled != null) {
      await prefs.setBool(_limitEnabledKey, next.limitEnabled);
    }
    if (speedPercent != null) {
      await prefs.setInt(_speedPercentKey, next.speedPercent);
    }
  }
}
