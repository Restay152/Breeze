import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:zephyr/main.dart';
import 'package:zephyr/widgets/comic_simplify_entry/comic_simplify_entry_info.dart';

/// 全局本地收藏键集合：漫画卡片上的收藏标记只订阅这里。
///
/// 数据源是 `UnifiedComicFavorite` 的未删除行；SQLite 表变更由 Rust 侧的
/// `ChangeBus` 在提交后广播，仓库的 `watchActiveKeys` 负责转成键集合。
/// 封面自修复、同步合并等写入也会触发，但键集合相同就不 emit。
class FavoriteKeysCubit extends Cubit<Set<String>> {
  FavoriteKeysCubit({bool autoStart = true}) : super(const <String>{}) {
    if (autoStart) {
      unawaited(_start());
    }
  }

  StreamSubscription<Set<String>>? _subscription;

  Future<void> _start() async {
    try {
      _subscription = database.favorites.watchActiveKeys().listen(
        (keys) {
          if (isClosed || setEquals(keys, state)) return;
          emit(keys);
        },
        onError: (Object error, StackTrace stackTrace) {
          logger.e('监听收藏标记失败', error: error, stackTrace: stackTrace);
        },
      );
    } catch (error, stackTrace) {
      logger.e('启动收藏标记监听失败', error: error, stackTrace: stackTrace);
    }
  }

  bool contains(String from, String comicId) =>
      state.contains(comicFavoriteKey(from, comicId));

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
