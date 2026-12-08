import 'dart:async';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/router/router.gr.dart';
import 'package:zephyr/page/image_search/cubit/image_search_cubit.dart';
import 'package:zephyr/page/image_search/service/image_search_history.dart';
import 'package:zephyr/ui/ui.dart';

void main() {
  testWidgets('复用搜图结果页时读取新的分享图片', (tester) async {
    final temp = Directory.systemTemp.createTempSync('breeze-share-test-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final shared = File('${temp.path}/shared');
    shared.writeAsBytesSync([1, 2, 3]);
    final router = RootStackRouter.build(
      routes: [AutoRoute(page: ImageSearchRoute.page, initial: true)],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router.config()));
    await tester.pumpAndSettle();
    final cubit = tester
        .element(find.byType(CalmPageScaffold))
        .read<ImageSearchCubit>();
    cubit.restoreHistory(
      ImageSearchHistoryEntry(
        jobId: 'previous',
        providerId: cubit.providerId,
        completedAt: DateTime(2026),
        strict: false,
        resize: true,
        partial: false,
        items: [],
        warnings: [],
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.phase, ImageSearchPhase.completed);

    await tester.runAsync(() async {
      final failed = cubit.stream.firstWhere(
        (state) => state.phase == ImageSearchPhase.failed,
      );
      unawaited(router.replace(ImageSearchRoute(sharedPath: shared.path)));
      await tester.pump();
      final state = await failed.timeout(const Duration(seconds: 5));
      expect(state.error, contains('JPEG'));
    });
    await tester.pumpAndSettle();
    expect(
      tester.element(find.byType(CalmPageScaffold)).read<ImageSearchCubit>(),
      same(cubit),
    );
  });
}
