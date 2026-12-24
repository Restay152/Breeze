import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/page/plugin_settings/cubit/plugin_settings_cubit.dart';
import 'package:zephyr/page/plugin_settings/widgets/plugin_settings_content.dart';
import 'package:zephyr/ui/ui.dart';

void main() {
  testWidgets('插件管理和删除操作共用一张卡片', (tester) async {
    var confirmations = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PluginSettingsContent(
            from: 'test',
            pluginRuntimeName: 'Test',
            state: const PluginSettingsState(loading: false),
            debugEnabled: false,
            debugUrl: '',
            deleted: false,
            pluginVersion: '1.0',
            onUpdateDebugConfig: ({required enabled, required url}) async {},
            onConfirmDeletePlugin: () async {
              confirmations++;
            },
            onUpdatePlugin: () async {},
            onOpenLoginPage: () async {},
            onOpenDetailPage: () async {},
            onCommitField: (_, _) async {},
            onRunAction: (_) async {},
          ),
        ),
      ),
    );
    final versionCard = find.ancestor(
      of: find.byIcon(Icons.sell_outlined),
      matching: find.byType(CalmCard),
    );
    final delete = find.descendant(
      of: versionCard,
      matching: find.byIcon(Icons.delete_outline_rounded),
    );
    expect(delete, findsOneWidget);
    await tester.tap(delete);
    expect(confirmations, 1);
  });

  testWidgets('插件设置开关项在开启与关闭状态下均渲染前置图标', (tester) async {
    Future<void> pumpWithSwitch(bool enabled) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PluginSettingsContent(
              from: 'test',
              pluginRuntimeName: 'Test',
              state: PluginSettingsState(
                loading: false,
                sections: const [
                  {
                    'title': '通用',
                    'fields': [
                      {'key': 'autoLogin', 'kind': 'switch', 'label': '自动登录'},
                    ],
                  },
                ],
                values: {'autoLogin': enabled},
              ),
              debugEnabled: false,
              debugUrl: '',
              deleted: false,
              pluginVersion: '1.0',
              onUpdateDebugConfig: ({required enabled, required url}) async {},
              onConfirmDeletePlugin: () async {},
              onUpdatePlugin: () async {},
              onOpenLoginPage: () async {},
              onOpenDetailPage: () async {},
              onCommitField: (_, _) async {},
              onRunAction: (_) async {},
            ),
          ),
        ),
      );
    }

    await pumpWithSwitch(true);
    expect(find.byIcon(Icons.toggle_on_outlined), findsOneWidget);
    expect(find.byIcon(Icons.toggle_off_outlined), findsNothing);

    await pumpWithSwitch(false);
    expect(find.byIcon(Icons.toggle_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.toggle_on_outlined), findsNothing);
  });
}
