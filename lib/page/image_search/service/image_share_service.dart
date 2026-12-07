import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 冷启动的分享由原生层暂存，待初始化和应用锁完成后消费。
class ImageShareService {
  ImageShareService._();
  static final instance = ImageShareService._();
  static const _channel = MethodChannel('com.zephyr.breeze/image_share');
  void Function(String)? _onImage;
  void Function(String)? _onError;
  bool _consuming = false;
  bool _again = false;
  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> attach({
    required void Function(String) onImage,
    required void Function(String) onError,
  }) async {
    if (!_supported) return;
    _onImage = onImage;
    _onError = onError;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'imageShared') await _consume();
    });
    await _consume();
  }

  Future<void> _consume() async {
    if (_consuming) {
      _again = true;
      return;
    }
    _consuming = true;
    try {
      do {
        _again = false;
        final result = await _channel.invokeMapMethod<String, dynamic>(
          'consume',
        );
        if (result?['error'] case final String error) _onError?.call(error);
        if (result?['path'] case final String path) {
          if (_onImage != null) {
            _onImage!(path);
          } else {
            await release(path);
          }
        }
      } while (_again);
    } on PlatformException catch (e) {
      _onError?.call(e.message ?? '无法接收分享图片');
    } finally {
      _consuming = false;
    }
  }

  void detach() {
    _onImage = null;
    _onError = null;
    _channel.setMethodCallHandler(null);
  }

  Future<void> release(String path) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('release', path);
    } on PlatformException {
      /* 缓存会在下次分享时清理。 */
    }
  }
}
