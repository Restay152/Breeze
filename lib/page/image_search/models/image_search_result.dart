import 'dart:typed_data';

import 'package:zephyr/util/json/json_value.dart';

const imageSearchPluginId = '89d027a9-8331-45bc-915c-ec688ee06d46';

class SearchImage {
  const SearchImage({
    required this.bytes,
    required this.name,
    required this.mimeType,
  });
  final Uint8List bytes;
  final String name;
  final String mimeType;
}

class ImageSearchItem {
  const ImageSearchItem({
    required this.id,
    required this.title,
    required this.sourceName,
    required this.score,
    required this.thumbnailUrl,
    required this.sourceUrl,
    this.pageNo,
    this.language = '',
    this.pluginId,
    this.comicId,
    this.extern = const {},
  });
  final String id;
  final String title;
  final String sourceName;
  final double score;
  final String thumbnailUrl;
  final String sourceUrl;
  final String? pageNo;
  final String language;
  final String? pluginId;
  final String? comicId;
  final Map<String, dynamic> extern;

  factory ImageSearchItem.fromMap(Map<String, dynamic> value) {
    final target = asJsonMap(value['readingTarget']);
    final score = value['score'];
    return ImageSearchItem(
      id: value['id']?.toString() ?? '',
      title: value['title']?.toString() ?? '',
      sourceName: value['sourceName']?.toString() ?? '',
      score: score is num && score.isFinite ? score.toDouble() : 0,
      thumbnailUrl: safeImageSearchUrl(value['thumbnailUrl']),
      sourceUrl: safeImageSearchUrl(value['sourceUrl']),
      pageNo: value['pageNo']?.toString(),
      language: value['language']?.toString().trim() ?? '',
      pluginId: target['pluginId']?.toString(),
      comicId: target['comicId']?.toString(),
      extern: asJsonMap(target['extern']),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'sourceName': sourceName,
    'score': score,
    'thumbnailUrl': thumbnailUrl,
    'sourceUrl': sourceUrl,
    'pageNo': pageNo,
    'language': language,
    if (pluginId != null && comicId != null)
      'readingTarget': {
        'pluginId': pluginId,
        'comicId': comicId,
        'extern': extern,
      },
  };
}

String safeImageSearchUrl(dynamic value) {
  final uri = Uri.tryParse(value?.toString() ?? '');
  if (uri == null ||
      !uri.hasAuthority ||
      !{'http', 'https'}.contains(uri.scheme)) {
    return '';
  }
  return uri.toString();
}

String resolveComicActionSource(
  Map<String, dynamic> payload,
  String currentFrom,
) {
  final explicit = payload['source']?.toString().trim() ?? '';
  return explicit.isEmpty ? currentFrom.trim() : explicit;
}
