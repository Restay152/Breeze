import 'dart:async';
import 'dart:typed_data';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/router/router.gr.dart';
import 'package:zephyr/page/image_search/cubit/image_search_cubit.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/page/image_search/service/image_search_service.dart';
import 'package:zephyr/page/image_search/view/image_search_page.dart';

class _RecordingApi implements ImageSearchApi {
  final uploads = <String>[];

  @override
  Future<Map<String, dynamic>> start(
    String jobId,
    SearchImage image, {
    required bool strict,
    required bool resize,
  }) async {
    uploads.add(image.name);
    return {
      'state': 'completed',
      'items': [
        {'id': jobId, 'title': image.name},
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> poll(String jobId) => throw StateError('任务已完成');
}

void main() {
  testWidgets('同一个结果页依次搜索两张分享图片', (tester) async {
    final png = Uint8List.fromList(
      img.encodePng(img.Image(width: 1, height: 1)),
    );
    final api = _RecordingApi();
    final cubit = ImageSearchCubit(
      api: api,
      prepareImage: (path) async =>
          SearchImage(bytes: png, name: path, mimeType: 'image/png'),
    );
    addTearDown(cubit.close);
    final router = RootStackRouter.build(
      routes: [
        AutoRoute(
          page: PageInfo(
            ImageSearchRoute.name,
            builder: (data) {
              final args = data.argsAs<ImageSearchRouteArgs>(
                orElse: () => const ImageSearchRouteArgs(),
              );
              return BlocProvider.value(
                value: cubit,
                child: ImageSearchView(
                  providerId: cubit.providerId,
                  sharedPath: args.sharedPath,
                ),
              );
            },
          ),
          initial: true,
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router.config()));
    await tester.pumpAndSettle();

    unawaited(router.replace(ImageSearchRoute(sharedPath: 'first.png')));
    await tester.pumpAndSettle();
    final firstResult = cubit.state.jobId;
    expect(cubit.state.items.single.title, 'first.png');

    unawaited(router.replace(ImageSearchRoute(sharedPath: 'second.png')));
    await tester.pumpAndSettle();
    expect(cubit.state.jobId, isNot(firstResult));
    expect(cubit.state.items.single.title, 'second.png');
    expect(api.uploads, ['first.png', 'second.png']);
  });
}
