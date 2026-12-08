import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zephyr/page/image_search/cubit/image_search_cubit.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/page/image_search/service/image_search_history.dart';
import 'package:zephyr/page/image_search/service/image_search_service.dart';

class FakeApi implements ImageSearchApi {
  int starts = 0;
  final polled = <String>[];
  final submitted = <String>[];
  Future<Map<String, dynamic>> Function()? onStart;
  Future<Map<String, dynamic>> Function()? onPoll;
  @override
  Future<Map<String, dynamic>> start(
    String jobId,
    SearchImage image, {
    required bool strict,
    required bool resize,
  }) {
    starts++;
    submitted.add(jobId);
    return onStart?.call() ?? Future.value({'state': 'queued'});
  }

  @override
  Future<Map<String, dynamic>> poll(String jobId) {
    polled.add(jobId);
    return onPoll?.call() ?? Future.value({'state': 'completed', 'items': []});
  }
}

void main() {
  final image = SearchImage(
    bytes: Uint8List.fromList([1, 2, 3]),
    name: 'query.jpg',
    mimeType: 'image/jpeg',
  );
  test('排队后显示部分结果及来源，不丢失警告', () async {
    final api = FakeApi()
      ..onPoll = () async => {
        'state': 'completed',
        'partial': true,
        'warnings': ['来源超时'],
        'items': [
          {
            'id': 'n:1',
            'title': '作品',
            'score': 78,
            'sourceName': 'NHentai',
            'readingTarget': {'pluginId': 'nh', 'comicId': '1'},
          },
        ],
      };
    final cubit = ImageSearchCubit(api: api, pollInterval: Duration.zero);
    addTearDown(cubit.close);
    await cubit.search(image);
    expect(cubit.state.phase, ImageSearchPhase.completed);
    expect(cubit.state.partial, isTrue);
    expect(cubit.state.warnings, ['来源超时']);
    expect(cubit.state.items.single.comicId, '1');
    expect(api.starts, 1);
  });

  test('上传响应丢失时查询原任务，不重复上传', () async {
    final api = FakeApi()
      ..onStart = () async => throw const SocketException('连接中断');
    final cubit = ImageSearchCubit(api: api);
    addTearDown(cubit.close);
    await cubit.search(image);
    expect(cubit.state.phase, ImageSearchPhase.completed);
    expect(api.starts, 1);
    expect(api.polled.single, api.submitted.single);
  });

  test('已完成任务去重保存，重启后恢复结果不会发起搜索', () async {
    final dir = await Directory.systemTemp.createTemp('breeze-history-test-');
    addTearDown(() => dir.delete(recursive: true));
    final history = ImageSearchHistoryStore(directory: () async => dir);
    final bytes = img.encodePng(img.Image(width: 240, height: 160));
    final query = SearchImage(
      bytes: bytes,
      name: 'query.png',
      mimeType: 'image/png',
    );
    Future<Map<String, dynamic>> completed() async => {
      'state': 'completed',
      'items': [
        {
          'id': '1',
          'title': '作品',
          'language': 'ja',
          'score': 82,
          'readingTarget': {
            'pluginId': 'source',
            'comicId': '1',
            'extern': {'page': 2},
          },
        },
      ],
      'warnings': ['部分来源不可用'],
      'partial': true,
    };
    final api = FakeApi()
      ..onStart = completed
      ..onPoll = completed;
    final cubit = ImageSearchCubit(api: api, history: history);
    addTearDown(cubit.close);
    await cubit.search(query);
    await cubit.retry();
    final reopenedStore = ImageSearchHistoryStore(directory: () async => dir);
    final saved = (await reopenedStore.load(imageSearchPluginId)).single;
    expect(saved.items.single.language, 'ja');
    expect(saved.items.single.extern['page'], 2);
    expect(img.decodeJpg(saved.thumbnail!)!.width, lessThanOrEqualTo(192));
    final reopenedApi = FakeApi();
    final reopened = ImageSearchCubit(api: reopenedApi, history: reopenedStore);
    addTearDown(reopened.close);
    reopened.restoreHistory(saved);
    await reopened.retry();
    expect(reopened.state.phase, ImageSearchPhase.completed);
    expect(reopened.state.partial, isTrue);
    expect(reopened.state.warnings, saved.warnings);
    expect(reopenedApi.starts, 0);
    expect(reopenedApi.polled, isEmpty);
    await reopenedStore.delete(imageSearchPluginId, jobId: saved.jobId);
    expect(await history.load(imageSearchPluginId), isEmpty);
  });

  test('查询失败后重试保留任务编号', () async {
    final api = FakeApi()
      ..onPoll = () async => throw const SocketException('断网');
    final cubit = ImageSearchCubit(api: api, pollInterval: Duration.zero);
    addTearDown(cubit.close);
    await cubit.search(image);
    final id = cubit.state.jobId;
    expect(cubit.state.phase, ImageSearchPhase.failed);
    api.onPoll = () async => {'state': 'completed', 'items': []};
    await cubit.retry();
    expect(cubit.state.phase, ImageSearchPhase.completed);
    expect(cubit.state.jobId, id);
    expect(api.starts, 1);
  });

  test('取消后新任务不被旧任务覆盖', () async {
    final pending = Completer<Map<String, dynamic>>();
    final api = FakeApi()..onStart = () => pending.future;
    final cubit = ImageSearchCubit(api: api);
    addTearDown(cubit.close);
    final first = cubit.search(image);
    cubit.cancel();
    api.onStart = () async => {
      'state': 'completed',
      'items': [],
      'warnings': ['新任务'],
    };
    await cubit.search(image);
    final id = cubit.state.jobId;
    pending.complete({'state': 'failed', 'message': '旧任务错误'});
    await first;
    expect(cubit.state.jobId, id);
    expect(cubit.state.warnings, ['新任务']);
    expect(cubit.state.phase, ImageSearchPhase.completed);
  });

  test('整体截止时间阻止无限轮询', () async {
    var now = DateTime(2026);
    final api = FakeApi()..onPoll = () async => {'state': 'running'};
    final cubit = ImageSearchCubit(
      api: api,
      timeout: const Duration(seconds: 3),
      now: () => now,
      sleep: (duration) async {
        now = now.add(duration);
      },
    );
    addTearDown(cubit.close);
    await cubit.search(image);
    expect(cubit.state.phase, ImageSearchPhase.failed);
    expect(cubit.state.error, contains('超时'));
    expect(api.polled.length, lessThanOrEqualTo(2));
  });

  test('只有服务端确认不存在的任务才重新上传', () async {
    final api = FakeApi()
      ..onStart = () async => {'state': 'failed', 'message': '失败'};
    final cubit = ImageSearchCubit(api: api);
    addTearDown(cubit.close);
    await cubit.search(image);
    api.onPoll = () async => {'state': 'not_found'};
    api.onStart = () async => {'state': 'completed', 'items': []};
    await cubit.retry();
    expect(api.starts, 2);
    expect(api.submitted[0], api.submitted[1]);
  });

  test('详情动作优先使用目标 source，并拒绝非网页链接', () {
    expect(resolveComicActionSource({'source': ' nh '}, 'soutu'), 'nh');
    expect(resolveComicActionSource({}, 'soutu'), 'soutu');
    expect(safeImageSearchUrl('javascript:alert(1)'), '');
    expect(safeImageSearchUrl('file:///sdcard/image.jpg'), '');
  });

  test('从无扩展名分享文件读取并压缩过宽图片', () async {
    final dir = await Directory.systemTemp.createTemp('breeze-soutu-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/shared');
    await file.writeAsBytes(img.encodePng(img.Image(width: 2100, height: 12)));
    final prepared = await prepareSearchImage(file.path);
    expect(img.decodeImage(prepared.bytes)!.width, lessThanOrEqualTo(2000));
    expect(prepared.mimeType, 'image/jpeg');
    expect(prepared.name, 'query.jpg');
    await file.writeAsBytes([1, 2, 3]);
    await expectLater(prepareSearchImage(file.path), throwsFormatException);
  });
}
