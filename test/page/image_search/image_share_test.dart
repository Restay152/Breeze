import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zephyr/page/image_search/service/image_share_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.zephyr.breeze/image_share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final service = ImageShareService.instance;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    service.detach();
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('初始化后消费冷启动暂存的分享', () async {
    final images = <String>[];
    messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'consume' ? {'path': '/cache/image'} : null,
    );
    await service.attach(onImage: images.add, onError: fail);
    expect(images, ['/cache/image']);
  });

  test('热启动通知与消费重叠时串行接收，不丢失后续分享', () async {
    final first = Completer<Map<String, String>>();
    var consumes = 0;
    final images = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'consume') return null;
      consumes++;
      if (consumes == 1) return first.future;
      return {'path': '/cache/second'};
    });
    final attached = service.attach(onImage: images.add, onError: fail);
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('imageShared'),
      ),
      null,
    );
    first.complete({'path': '/cache/first'});
    await attached;
    expect(images, ['/cache/first', '/cache/second']);
    expect(consumes, 2);
  });

  test('离开主界面后收到的临时文件交回原生层清理', () async {
    final pending = Completer<Map<String, String>>();
    final released = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'consume') return pending.future;
      if (call.method == 'release') released.add(call.arguments as String);
      return null;
    });
    final attached = service.attach(
      onImage: (_) => fail('不应跳转页面'),
      onError: fail,
    );
    service.detach();
    pending.complete({'path': '/cache/orphan'});
    await attached;
    expect(released, ['/cache/orphan']);
  });

  test('多图或读取失败提示通过同一消费通道展示', () async {
    final errors = <String>[];
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {'error': '每次请只分享一张图片'},
    );
    await service.attach(onImage: (_) => fail('无有效图片'), onError: errors.add);
    expect(errors.single, contains('一张'));
  });
}
