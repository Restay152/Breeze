import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:mime/mime.dart';
import 'package:zephyr/network/http/plugin/unified_comic_plugin.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/plugin/plugin_registry_service.dart';

abstract interface class ImageSearchApi {
  Future<Map<String, dynamic>> start(
    String jobId,
    SearchImage image, {
    required bool strict,
    required bool resize,
  });
  Future<Map<String, dynamic>> poll(String jobId);
}

class PluginImageSearchApi implements ImageSearchApi {
  const PluginImageSearchApi({this.providerId = imageSearchPluginId});
  final String providerId;

  Future<Map<String, dynamic>> _call(
    String method,
    Map<String, dynamic> core,
  ) async {
    final plugin = PluginRegistryService.I.getByUuid(providerId);
    if (plugin == null || !plugin.isActive) {
      throw StateError('搜图插件未启用，请在插件管理中启用。');
    }
    return (await callUnifiedComicPlugin(
      pluginId: providerId,
      fnPath: method,
      core: core,
    )).data;
  }

  @override
  Future<Map<String, dynamic>> start(
    String jobId,
    SearchImage image, {
    required bool strict,
    required bool resize,
  }) => _call('startImageSearch', {
    'jobId': jobId,
    'image': {
      'name': image.name,
      'mimeType': image.mimeType,
      'base64': base64Encode(image.bytes),
    },
    'options': {'strict': strict, 'resize': resize},
  });

  @override
  Future<Map<String, dynamic>> poll(String jobId) =>
      _call('pollImageSearch', {'jobId': jobId});
}

Future<SearchImage> prepareSearchImage(String path) async {
  final file = File(path);
  if (await file.length() > 25 * 1024 * 1024) {
    throw const FormatException('请选择小于 25 MiB 的图片。');
  }
  final bytes = await file.readAsBytes();
  final mime = lookupMimeType(path, headerBytes: bytes);
  if (!{'image/jpeg', 'image/png', 'image/webp'}.contains(mime)) {
    throw const FormatException('仅支持 JPEG、PNG、WebP 图片。');
  }
  final processed = await compute(_prepareBytes, bytes);
  final outputMime = lookupMimeType('query', headerBytes: processed) ?? mime!;
  final extension = outputMime == 'image/png'
      ? 'png'
      : outputMime == 'image/webp'
      ? 'webp'
      : 'jpg';
  return SearchImage(
    bytes: processed,
    name: 'query.$extension',
    mimeType: outputMime,
  );
}

Uint8List _prepareBytes(Uint8List bytes) {
  final decoder = img.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (info == null || info.width * info.height > 40000000) {
    throw const FormatException('图片无效或尺寸过大。');
  }
  if (info.width <= 2000 && bytes.length <= 5 * 1024 * 1024) return bytes;
  final decoded = decoder!.decodeFrame(0);
  if (decoded == null) throw const FormatException('无法解码图片。');
  img.Image image = decoded;
  if (image.width > 2000) image = img.copyResize(image, width: 2000);
  for (final quality in [90, 80, 70]) {
    final encoded = Uint8List.fromList(img.encodeJpg(image, quality: quality));
    if (encoded.length <= 5 * 1024 * 1024) return encoded;
    image = img.copyResize(image, width: (image.width * 0.8).round());
  }
  throw const FormatException('图片压缩后仍超过 5 MiB，请先裁剪图片。');
}
