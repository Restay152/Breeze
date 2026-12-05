/// OS / Web 之外的插件桥工厂入口。
///
/// 条件导入在 `plugin_runtime_bridge.dart`：
/// `plugin_runtime_bridge_factory_stub.dart if (dart.library.io) ..._io.dart`。
/// 所以本文件只在原生平台被编译，能直接依赖 FRB。
library;

import 'package:zephyr/plugin/plugin_runtime_bridge.dart';
import 'package:zephyr/plugin/plugin_runtime_bridge_frb.dart';

PluginRuntimeBridge createBridge() => const FrbPluginRuntimeBridge();
