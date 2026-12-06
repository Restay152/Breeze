import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/global/global_setting.dart';
import 'package:zephyr/i18n/strings.g.dart';
import 'package:zephyr/page/mobile_tab_scaffold.dart';
import 'package:zephyr/page/search/widget/searchable_list_scaffold.dart';
import 'package:zephyr/ui/ui.dart';

class _MountTracker extends StatefulWidget {
  const _MountTracker({required this.label, required this.mountedLabels});

  final String label;
  final List<String> mountedLabels;

  @override
  State<_MountTracker> createState() => _MountTrackerState();
}

class _MountTrackerState extends State<_MountTracker> {
  @override
  void initState() {
    super.initState();
    widget.mountedLabels.add(widget.label);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Text('page:${widget.label}')));
  }
}

class _TabHost extends StatefulWidget {
  const _TabHost({required this.mountedLabels});

  final List<String> mountedLabels;

  @override
  State<_TabHost> createState() => _TabHostState();
}

class _TabHostState extends State<_TabHost> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return MobileTabScaffold(
      index: _index,
      exitOnBack: false,
      onChanged: (next) => setState(() => _index = next),
      items: const [
        CalmNavItem(label: '首页', icon: Icons.home_outlined),
        CalmNavItem(label: '云收藏', icon: Icons.cloud_outlined),
        CalmNavItem(label: '书架', icon: Icons.menu_book_outlined),
        CalmNavItem(label: '更多', icon: Icons.apps_outlined),
      ],
      pages: [
        _MountTracker(label: 'home', mountedLabels: widget.mountedLabels),
        _MountTracker(label: 'cloud', mountedLabels: widget.mountedLabels),
        _MountTracker(label: 'shelf', mountedLabels: widget.mountedLabels),
        _MountTracker(label: 'more', mountedLabels: widget.mountedLabels),
      ],
    );
  }
}

ThemeData _theme() => CalmTheme.build(
  brightness: Brightness.light,
  layoutMode: CalmLayoutMode.phone,
);

void main() {
  setUp(() async {
    await LocaleSettings.setLocale(AppLocale.zhCn);
    addTearDown(LocaleSettings.useDeviceLocale);
    final prevEInk = eInkInstantRoutes;
    addTearDown(() => eInkInstantRoutes = prevEInk);
  });

  testWidgets('MobileTabScaffold 跨页切换不挂载中间 tab', (tester) async {
    eInkInstantRoutes = false;
    final mounted = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: _TabHost(mountedLabels: mounted),
      ),
    );
    await tester.pumpAndSettle();
    expect(mounted, ['home']);

    // 从首页(0)直接切到更多(3)，不应触发云收藏(1)与书架(2)的挂载。
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();

    expect(find.text('page:more'), findsOneWidget);
    expect(mounted, ['home', 'more']);
  });

  testWidgets('MobileTabScaffold 在墨水屏模式下去掉切换动画', (tester) async {
    eInkInstantRoutes = true;
    final mounted = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: _TabHost(mountedLabels: mounted),
      ),
    );
    await tester.pump();

    final indicator = tester.widget<AnimatedAlign>(find.byType(AnimatedAlign));
    expect(indicator.duration, Duration.zero);

    await tester.tap(find.text('云收藏'));
    await tester.pump();
    expect(find.text('page:cloud'), findsOneWidget);
  });

  testWidgets('CalmSegmentedControl 脱离 Material 祖先与未命中值均不崩溃且不误高亮', (
    tester,
  ) async {
    String? picked;

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Center(
          child: CalmSegmentedControl<String>(
            value: 'missing',
            onChanged: (v) => picked = v,
            options: const [
              (value: 'a', label: '甲', icon: Icons.star_outline),
              (value: 'b', label: '乙', icon: Icons.book_outlined),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect((tabBar.indicator as BoxDecoration).color, isNull);

    await tester.tap(find.text('乙'));
    await tester.pump();
    expect(picked, 'b');
  });

  testWidgets('SearchableListScaffold 展开搜索时按返回先关闭搜索框再退出页面', (tester) async {
    final observedQueries = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SearchableListScaffold(
                        title: '测试列表',
                        builder: (_, query) {
                          observedQueries.add(query);
                          return Center(child: Text('query:$query'));
                        },
                      ),
                    ),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('测试列表'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pumpAndSettle();
    expect(find.text('query:abc'), findsOneWidget);

    // 第一次返回：仅收起搜索框并清空关键词，留在列表页。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('测试列表'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('query:'), findsOneWidget);

    // 第二次返回：正常退出页面。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('打开'), findsOneWidget);
  });
}
