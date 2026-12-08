import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/util/json/json_value.dart';

class ImageSearchHistoryEntry {
  const ImageSearchHistoryEntry({
    required this.jobId,
    required this.providerId,
    required this.completedAt,
    required this.strict,
    required this.resize,
    required this.partial,
    required this.items,
    required this.warnings,
    this.thumbnail,
  });

  final String jobId;
  final String providerId;
  final DateTime completedAt;
  final bool strict;
  final bool resize;
  final bool partial;
  final List<ImageSearchItem> items;
  final List<String> warnings;
  final Uint8List? thumbnail;

  factory ImageSearchHistoryEntry.fromMap(Map<String, dynamic> value) =>
      ImageSearchHistoryEntry(
        jobId: value['jobId'] as String,
        providerId: value['providerId'] as String,
        completedAt: DateTime.parse(value['completedAt'] as String),
        strict: value['strict'] == true,
        resize: value['resize'] != false,
        partial: value['partial'] == true,
        items: asJsonListOfMaps(value['items'])
            .map(ImageSearchItem.fromMap)
            .toList(),
        warnings: asJsonList(value['warnings']).whereType<String>().toList(),
        thumbnail: switch (value['thumbnail']) {
          final String encoded => base64Decode(encoded),
          _ => null,
        },
      );

  Map<String, dynamic> toMap() => {
    'jobId': jobId,
    'providerId': providerId,
    'completedAt': completedAt.toUtc().toIso8601String(),
    'strict': strict,
    'resize': resize,
    'partial': partial,
    'items': items.map((item) => item.toMap()).toList(),
    'warnings': warnings,
    if (thumbnail != null) 'thumbnail': base64Encode(thumbnail!),
  };
}

/// 保留最近 50 次完成的搜索，写入应用私有目录，不保存原图。
class ImageSearchHistoryStore {
  ImageSearchHistoryStore({this.directory = getApplicationSupportDirectory});

  static final instance = ImageSearchHistoryStore();
  final Future<Directory> Function() directory;
  Future<void> _pending = Future<void>.value();

  Future<File> _file() async =>
      File(p.join((await directory()).path, 'image_search_history.json'));

  Future<List<ImageSearchHistoryEntry>> load(String providerId) async {
    await _pending;
    final entries = await _read(await _file());
    return entries.where((entry) => entry.providerId == providerId).toList();
  }

  Future<void> save(
    ImageSearchHistoryEntry entry, {
    required Uint8List image,
  }) => _write((entries) async {
    final thumbnail = await compute(_historyThumbnail, image);
    return [
      {
        ...entry.toMap(),
        if (thumbnail != null) 'thumbnail': base64Encode(thumbnail),
      },
      for (final old in entries)
        if (old.jobId != entry.jobId || old.providerId != entry.providerId)
          old.toMap(),
    ].take(50).toList();
  });

  Future<void> delete(String providerId, {String? jobId}) => _write(
    (entries) async => [
      for (final entry in entries)
        if (entry.providerId != providerId ||
            (jobId != null && entry.jobId != jobId))
          entry.toMap(),
    ],
  );

  Future<List<ImageSearchHistoryEntry>> _read(File file) async {
    if (!await file.exists()) return [];
    final raw = jsonDecode(await file.readAsString());
    return asJsonListOfMaps(raw).map(ImageSearchHistoryEntry.fromMap).toList();
  }

  Future<void> _write(
    Future<List<Map<String, dynamic>>> Function(List<ImageSearchHistoryEntry>)
    update,
  ) {
    // 串行提交，避免多个搜图页或删除动作覆盖已经保存的数据。
    final operation = _pending.then((_) async {
      final file = await _file();
      final entries = await update(await _read(file));
      await file.parent.create(recursive: true);
      final pending = File('${file.path}.tmp');
      await pending.writeAsString(jsonEncode(entries), flush: true);
      await pending.rename(file.path);
    });
    _pending = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }
}

Uint8List? _historyThumbnail(Uint8List bytes) {
  final image = img.findDecoderForData(bytes)?.decode(bytes, frame: 0);
  if (image == null) return null;
  const bound = 192;
  final scale = bound / math.max(image.width, image.height);
  final thumbnail = image.width <= bound && image.height <= bound
      ? image
      : img.copyResize(
          image,
          width: math.max(1, (image.width * scale).round()),
          height: math.max(1, (image.height * scale).round()),
        );
  return img.encodeJpg(thumbnail, quality: 75);
}
