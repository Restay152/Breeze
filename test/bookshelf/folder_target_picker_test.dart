import 'package:flutter_test/flutter_test.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/page/bookshelf/widgets/folder_target_picker.dart';

ComicFolder _folder(
  String syncId,
  String name, {
  String? parentSyncId,
  int createdAt = 0,
}) {
  return ComicFolder(
    syncId: syncId,
    parentSyncId: parentSyncId,
    uniqueKey: '$parentSyncId|$name|favorite',
    name: name,
    typeData: ComicFolderType.favorite.name,
    versionVector: const <String, int>{'test': 1},
    createdAt: createdAt,
    updatedAt: createdAt,
  );
}

void main() {
  test('buildFolderForest preserves database order among siblings', () {
    final forest = buildFolderForest([
      _folder('new', '新建文件夹', createdAt: 30),
      _folder('old', '旧文件夹', createdAt: 10),
      _folder('mid', '中间文件夹', createdAt: 20),
    ]);

    expect(forest.map((node) => node.folder.syncId), ['new', 'old', 'mid']);
  });

  test('child listed before its parent is still nested under it', () {
    final forest = buildFolderForest([
      // 子文件夹创建时间晚于父级，降序排列时会先出现。
      _folder('child', '子文件夹', parentSyncId: 'parent', createdAt: 20),
      _folder('parent', '父文件夹', createdAt: 10),
    ]);

    expect(forest.map((node) => node.folder.syncId), ['parent']);
    expect(forest.single.children.map((node) => node.folder.syncId), ['child']);
  });

  test('orphan folder without a parent falls back to root', () {
    final forest = buildFolderForest([
      _folder('orphan', '孤儿文件夹', parentSyncId: 'missing', createdAt: 20),
    ]);

    expect(forest.map((node) => node.folder.syncId), ['orphan']);
  });
}
