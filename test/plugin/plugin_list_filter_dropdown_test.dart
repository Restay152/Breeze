import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/page/comic_list/scene_filter/plugin_list_filter_dialog.dart';
import 'package:zephyr/page/comic_list/scene_filter/plugin_list_filter_schema.dart';
import 'package:zephyr/ui/ui.dart';

void main() {
  testWidgets(
    '云端收藏筛选从底部滑入，支持拖动关闭和确认排序',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 800);
      tester.view.padding = const FakeViewPadding(top: 30, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 30, bottom: 34);
      addTearDown(tester.view.reset);

      late BuildContext page;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              page = context;
              return const Scaffold();
            },
          ),
        ),
      );
      Future<Map<String, String>?> openFilter() => PluginListFilterDialog.show(
        page,
        scheme: PluginListFilterSchema.fromMap({
          'title': '云端收藏筛选',
          'fields': [
            {
              'key': 'sort',
              'kind': 'choice',
              'label': '排序',
              'options': [
                {'label': '新到旧', 'value': 'desc'},
                {'label': '旧到新', 'value': 'asc'},
              ],
            },
          ],
        }),
        initialSelections: const {'sort': 'desc'},
      );
      final dismissed = openFilter();
      final panel = find.byType(CalmDialogSurface);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final enteringTop = tester.getTopLeft(panel).dy;
      await tester.pumpAndSettle();
      final bounds = tester.getRect(panel);
      expect(enteringTop, inExclusiveRange(bounds.top, 800.0));
      final confirm = find.widgetWithText(CalmButton, '确定');
      expect(bounds.bottom, 800);
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(766));
      await tester.tap(find.text('旧到新'));
      await tester.pumpAndSettle();

      // 抓手高 4，距面板顶部 10。从短条正中按下，松手之前面板就应跟手移动。
      final drag = await tester.startGesture(
        bounds.topCenter + const Offset(0, 12),
      );
      await drag.moveBy(const Offset(0, 24));
      await drag.moveBy(Offset(0, bounds.height * 0.65));
      await tester.pump();
      expect(tester.getTopLeft(panel).dy, greaterThan(bounds.top));
      await drag.up();
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(await dismissed, isNull);

      final result = openFilter();
      await tester.pumpAndSettle();
      final originalSort = find.widgetWithText(CalmFilterChip, '新到旧');
      expect(tester.widget<CalmFilterChip>(originalSort).selected, isTrue);
      await tester.tap(find.text('旧到新'));
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(await result, {'sort': 'asc'});
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  test('parses dropdown filter field and resolves defaults', () {
    final schema = PluginListFilterSchema.fromMap({
      'title': '筛选',
      'fields': [
        {
          'key': 'week',
          'kind': 'dropdown',
          'label': '更新时间',
          'options': [
            {
              'label': '第2期',
              'value': 'w2',
              'result': {
                'core': {'week': 'w2'},
              },
            },
            {
              'label': '第1期',
              'value': 'w1',
              'result': {
                'core': {'week': 'w1'},
              },
            },
          ],
        },
        {
          'key': 'type',
          'kind': 'choice',
          'label': '分类',
          'options': [
            {
              'label': '日漫',
              'value': 'manga',
              'result': {
                'core': {'type': 'manga'},
              },
            },
          ],
        },
      ],
    });

    final resolved = schema.resolve(
      requestedSelections: const {'week': 'w2'},
      defaultSelections: const {'week': 'w1', 'type': 'manga'},
    );

    expect(resolved.selections, {'week': 'w2', 'type': 'manga'});
    expect(resolved.core, {'week': 'w2', 'type': 'manga'});
  });

  testWidgets('filter dialog dropdown selects options and renders children', (
    tester,
  ) async {
    final schema = PluginListFilterSchema.fromMap({
      'title': '筛选',
      'fields': [
        {
          'key': 'week',
          'kind': 'dropdown',
          'label': '更新时间',
          'options': [
            for (var i = 0; i < 30; i++)
              {'label': '第${i + 1}期', 'value': 'w${i + 1}', 'result': {}},
          ],
        },
        {
          'key': 'type',
          'kind': 'dropdown',
          'label': '分类',
          'options': [
            {
              'label': '日漫',
              'value': 'manga',
              'result': {},
              'children': [
                {'label': '汉化', 'value': 'manga_cn', 'result': {}},
              ],
            },
          ],
        },
      ],
    });

    Map<String, String>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await PluginListFilterDialog.show(
                    context,
                    scheme: schema,
                    initialSelections: const {'week': 'w1', 'type': 'manga'},
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('更新时间'), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('第1期'), findsOneWidget);

    await tester.tap(find.text('第1期'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第2期'));
    await tester.pumpAndSettle();
    expect(find.text('第2期'), findsOneWidget);

    // children 选项以缩进项直接渲染，可直接选中。
    await tester.tap(find.text('日漫'));
    await tester.pumpAndSettle();
    expect(find.textContaining('汉化'), findsOneWidget);
    await tester.tap(find.textContaining('汉化'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(result, {'week': 'w2', 'type': 'manga_cn'});
  });
  testWidgets('back closes the dropdown before the filter dialog', (
    tester,
  ) async {
    final schema = PluginListFilterSchema.fromMap({
      'title': '筛选',
      'fields': [
        {
          'key': 'week',
          'kind': 'dropdown',
          'label': '更新时间',
          'options': [
            {'label': '第2期', 'value': 'w2', 'result': {}},
            {'label': '第1期', 'value': 'w1', 'result': {}},
          ],
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  PluginListFilterDialog.show(
                    context,
                    scheme: schema,
                    initialSelections: const {'week': 'w1'},
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第1期'));
    await tester.pumpAndSettle();
    expect(find.text('第2期'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('第2期'), findsNothing);
    expect(find.text('确定'), findsOneWidget);
  });
}
