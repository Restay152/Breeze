import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:zephyr/main.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';

/// 个人插件随应用打包，不从公共插件目录下载。
Future<void> ensurePersonalImageSearchPluginInstalled() async {
  const version = '0.2.0';
  final existing = await database.plugins.getInfoByUuid(imageSearchPluginId);
  if (existing != null && (existing.version == version || existing.isDeleted)) {
    return;
  }
  final script = await rootBundle.loadString(
    'asset/plugins/soutubot.bundle.cjs',
  );
  final now = DateTime.now().toUtc();
  final info =
      existing ??
      PluginInfo(
        uuid: imageSearchPluginId,
        version: version,
        originScript: script,
        lastLoadSuccess: true,
        insertedAt: now,
        updatedAt: now,
        isEnabled: true,
        isDeleted: false,
        debug: false,
      );
  info
    ..version = version
    ..originScript = script
    ..updatedAt = now
    ..getInfoJson = jsonEncode({
      'uuid': imageSearchPluginId,
      'name': '搜图 Bot',
      'version': version,
      'iconUrl': 'https://soutubot.moe/static/favicon.ico',
      'describe': '分享图片即搜图，结果可跳转到已安装图源。',
      'function': [
        {
          'id': 'image-search',
          'title': '以图搜图',
          'action': {
            'type': 'openImageSearch',
            'payload': {'source': imageSearchPluginId},
          },
        },
      ],
    });
  await database.plugins.putInfoWithScript(info);
}
