import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:scrollview_observer/scrollview_observer.dart';
import 'package:zephyr/config/global/global_setting.dart';
import 'package:zephyr/cubit/comic_read_preference_cubit.dart';
import 'package:zephyr/page/comic_read/cubit/reader_cubit.dart';
import 'package:zephyr/page/comic_read/widgets/controls/slider.dart';
import 'package:zephyr/page/comic_read/widgets/layout/read_layout.dart';

void main() {
  testWidgets('进度条数字浮层不继承 MaterialApp 兜底文字样式', (tester) async {
    final globalCubit = GlobalSettingCubit();
    final readerCubit = ReaderCubit()
      ..updateTotalSlots(10)
      ..updateCurrentSlot(2);
    final pageController = PageController();
    addTearDown(pageController.dispose);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: globalCubit),
          BlocProvider.value(value: ComicReadPreferenceCubit()),
          BlocProvider.value(value: readerCubit),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                SliderWidget(
                  observerController: ListObserverController(),
                  pageController: pageController,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final readSetting = globalCubit.state.readSetting;
    final toastMessage = getDisplayPageNumber(
      slotIndex: 5,
      enableDoublePage: readSetting.doublePageMode,
      insertLeadingBlank:
          readSetting.doublePageMode && readSetting.doublePageLeadingBlank,
    ).toString();

    tester.widget<Slider>(find.byType(Slider)).onChanged!(5);
    await tester.pump();

    final toast = find.byWidgetPredicate(
      (widget) =>
          widget is RichText && widget.text.toPlainText() == toastMessage,
    );
    expect(toast, findsOneWidget);

    final style = tester.widget<RichText>(toast).text.style;
    expect(style?.decoration, isNot(TextDecoration.underline));
    expect(style?.decorationColor, isNot(const Color(0xFFFFFF00)));
  });
}
