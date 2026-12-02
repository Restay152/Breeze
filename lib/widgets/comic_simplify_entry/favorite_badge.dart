import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/global/global_setting.dart';
import 'package:zephyr/cubit/favorite_keys_cubit.dart';
import 'package:zephyr/ui/ui.dart';
import 'package:zephyr/widgets/comic_simplify_entry/comic_simplify_entry_info.dart';

/// 封面左上角的本地收藏标记。
///
/// 只订阅全局收藏键集合；未收藏时返回空。没有全局 cubit 的预览/测试环境
/// 直接隐藏，避免底层卡片强依赖 provider。
class ComicFavoriteBadge extends StatelessWidget {
  const ComicFavoriteBadge({
    super.key,
    required this.from,
    required this.comicId,
    this.visible = true,
  });

  final String from;
  final String comicId;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final source = from.trim();
    if (!visible || source.isEmpty || comicId.isEmpty) {
      return const SizedBox.shrink();
    }

    final cubit = context.read<FavoriteKeysCubit?>();
    if (cubit == null) {
      return const SizedBox.shrink();
    }

    final key = comicFavoriteKey(source, comicId);
    Widget favoriteBadge() {
      return BlocSelector<FavoriteKeysCubit, Set<String>, bool>(
        selector: (keys) => keys.contains(key),
        builder: (context, isFavorite) {
          if (!isFavorite) {
            return const SizedBox.shrink();
          }
          final c = context.calm;
          final m = context.calmMetrics;
          final size = m.isMobile ? 24.0 : 22.0;
          return IgnorePointer(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: 0.92),
                shape: BoxShape.circle,
                border: Border.all(color: c.border, width: 1),
                boxShadow: c.shadowSm,
              ),
              child: Icon(
                Icons.star_rounded,
                size: size * 0.62,
                color: c.warning,
              ),
            ),
          );
        },
      );
    }

    final settingCubit = context.read<GlobalSettingCubit?>();
    if (settingCubit == null) {
      return favoriteBadge();
    }
    return BlocSelector<GlobalSettingCubit, GlobalSettingState, bool>(
      selector: (settings) => settings.bookshelfSetting.showFavoriteBadge,
      builder: (context, enabled) =>
          enabled ? favoriteBadge() : const SizedBox.shrink(),
    );
  }
}
