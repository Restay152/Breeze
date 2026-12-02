import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/global/global_setting.dart';
import 'package:zephyr/cubit/favorite_keys_cubit.dart';
import 'package:zephyr/widgets/comic_simplify_entry/favorite_badge.dart';

class _TestFavoriteKeysCubit extends FavoriteKeysCubit {
  _TestFavoriteKeysCubit() : super(autoStart: false);

  void setKeys(Set<String> keys) => emit(keys);
}

class _TestGlobalSettingCubit extends GlobalSettingCubit {
  @override
  void updateState(GlobalSettingState Function(GlobalSettingState) updates) {
    emit(updates(state));
  }
}

void main() {
  testWidgets('收藏键存在时显示星标，移除后隐藏', (tester) async {
    final cubit = _TestFavoriteKeysCubit();
    addTearDown(cubit.close);

    await tester.pumpWidget(
      BlocProvider<FavoriteKeysCubit>.value(
        value: cubit,
        child: const MaterialApp(
          home: Scaffold(
            body: ComicFavoriteBadge(from: 'plugin-a', comicId: '1'),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.star_rounded), findsNothing);

    cubit.setKeys(<String>{'plugin-a:1'});
    await tester.pump();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);

    cubit.setKeys(<String>{});
    await tester.pumpAndSettle();
    expect(cubit.state, isEmpty);
    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });

  testWidgets('关闭封面收藏标记后隐藏，打开后恢复', (tester) async {
    final keys = _TestFavoriteKeysCubit()..setKeys(<String>{'plugin-a:1'});
    final settings = _TestGlobalSettingCubit();
    addTearDown(keys.close);
    addTearDown(settings.close);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<FavoriteKeysCubit>.value(value: keys),
          BlocProvider<GlobalSettingCubit>.value(value: settings),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: ComicFavoriteBadge(from: 'plugin-a', comicId: '1'),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.star_rounded), findsOneWidget);

    settings.updateBookshelfSetting(
      (current) => current.copyWith(showFavoriteBadge: false),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_rounded), findsNothing);

    settings.updateBookshelfSetting(
      (current) => current.copyWith(showFavoriteBadge: true),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  testWidgets('source 或 comicId 为空时不显示', (tester) async {
    final cubit = _TestFavoriteKeysCubit()..setKeys(<String>{':1'});
    addTearDown(cubit.close);

    await tester.pumpWidget(
      BlocProvider<FavoriteKeysCubit>.value(
        value: cubit,
        child: const MaterialApp(
          home: Scaffold(
            body: ComicFavoriteBadge(from: ' ', comicId: '1'),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.star_rounded), findsNothing);
  });
}
