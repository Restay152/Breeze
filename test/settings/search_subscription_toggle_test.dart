import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/global/global_setting.dart';
import 'package:zephyr/i18n/strings.g.dart';
import 'package:zephyr/page/comic_follow/cubit/comic_follow_cubit.dart';
import 'package:zephyr/page/comic_follow/cubit/search_subscription_cubit.dart';
import 'package:zephyr/page/comic_follow/view/comic_follow_page.dart';
import 'package:zephyr/page/setting/global/appearance_setting_page.dart';

class _TestGlobalSettingCubit extends GlobalSettingCubit {
  @override
  void updateState(GlobalSettingState Function(GlobalSettingState) updates) {
    emit(updates(state));
  }

  void setShowSearchSubscription(bool value) {
    emit(state.copyWith(showSearchSubscription: value));
  }
}

class _TestComicFollowCubit extends ComicFollowCubit {
  @override
  Future<void> loadFromDatabase() async {}

  @override
  Future<void> refreshHistories() async {}
}

class _TestSearchSubscriptionCubit extends SearchSubscriptionCubit {
  _TestSearchSubscriptionCubit() : super(loadOnCreate: false);

  @override
  Future<void> loadFromDatabase() async {}
}

void main() {
  testWidgets('外观设置页开关可切换 showSearchSubscription', (tester) async {
    await LocaleSettings.setLocale(AppLocale.zhCn);
    final cubit = _TestGlobalSettingCubit();
    await tester.pumpWidget(
      BlocProvider<GlobalSettingCubit>.value(
        value: cubit,
        child: const MaterialApp(home: AppearanceSettingPage()),
      ),
    );

    await tester.scrollUntilVisible(
      find.text(t.settings.showSearchSubscription),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text(t.settings.showSearchSubscription), findsOneWidget);
    await tester.tap(find.text(t.settings.showSearchSubscription));
    await tester.pump();
    expect(cubit.state.showSearchSubscription, isFalse);
  });

  testWidgets('关闭搜索订阅后追更页隐藏页签，重新开启恢复', (tester) async {
    await LocaleSettings.setLocale(AppLocale.zhCn);
    final cubit = _TestGlobalSettingCubit();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<GlobalSettingCubit>.value(value: cubit),
          BlocProvider<ComicFollowCubit>(
            create: (_) => _TestComicFollowCubit(),
          ),
          BlocProvider<SearchSubscriptionCubit>(
            create: (_) => _TestSearchSubscriptionCubit(),
          ),
        ],
        child: const MaterialApp(home: ComicFollowPage()),
      ),
    );
    await tester.pump();

    expect(find.text(t.searchSubscription.title), findsOneWidget);

    cubit.setShowSearchSubscription(false);
    await tester.pump();
    await tester.pump();
    expect(find.text(t.searchSubscription.title), findsNothing);

    cubit.setShowSearchSubscription(true);
    await tester.pump();
    await tester.pump();
    expect(find.text(t.searchSubscription.title), findsOneWidget);
  });
}
