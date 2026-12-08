import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/router/router.gr.dart';
import 'package:zephyr/i18n/strings.g.dart';
import 'package:zephyr/page/image_search/cubit/image_search_cubit.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/page/image_search/service/image_search_history.dart';
import 'package:zephyr/page/image_search/service/image_search_service.dart';
import 'package:zephyr/page/image_search/service/image_share_service.dart';
import 'package:zephyr/page/image_search/view/image_search_history_sheet.dart';
import 'package:zephyr/plugin/plugin_registry_service.dart';
import 'package:zephyr/type/enum.dart';
import 'package:zephyr/ui/ui.dart';
import 'package:zephyr/widgets/comic_simplify_entry/cover.dart';
import 'package:zephyr/widgets/toast.dart';

@RoutePage()
class ImageSearchPage extends StatelessWidget {
  const ImageSearchPage({super.key, this.providerId, this.sharedPath});
  final String? providerId;
  final String? sharedPath;
  @override
  Widget build(BuildContext context) {
    final source = providerId ?? imageSearchPluginId;
    return BlocProvider(
      create: (_) => ImageSearchCubit(
        api: PluginImageSearchApi(providerId: source),
        providerId: source,
        history: ImageSearchHistoryStore.instance,
        onHistoryError: () => showErrorToast(t.imageSearch.historySaveFailed),
      ),
      child: ImageSearchView(providerId: source, sharedPath: sharedPath),
    );
  }
}

class ImageSearchView extends StatefulWidget {
  const ImageSearchView({super.key, required this.providerId, this.sharedPath});
  final String providerId;
  final String? sharedPath;
  @override
  State<ImageSearchView> createState() => _ImageSearchViewState();
}

class _ImageSearchViewState extends State<ImageSearchView> {
  final _scroll = ScrollController();
  ImageSearchHistoryEntry? _shownHistory;

  @override
  void initState() {
    super.initState();
    final path = widget.sharedPath;
    if (path != null) unawaited(_searchShared(path));
  }

  @override
  void didUpdateWidget(covariant ImageSearchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // auto_route 可以复用同名页面，新的分享仍需提交给当前搜索任务。
    final path = widget.sharedPath;
    if (path != null && path != oldWidget.sharedPath) {
      unawaited(_searchShared(path));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _searchShared(String path) async {
    try {
      _shownHistory = null;
      _showTop();
      await context.read<ImageSearchCubit>().selectPath(path);
    } finally {
      await ImageShareService.instance.release(path);
    }
  }

  Future<void> _pick() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'Image',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
          mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        ),
      ],
    );
    if (file != null && mounted) {
      _shownHistory = null;
      _showTop();
      await context.read<ImageSearchCubit>().selectPath(file.path);
    }
  }

  Future<void> _openHistory() async {
    final sharedPath = widget.sharedPath;
    final entry = await showModalBottomSheet<ImageSearchHistoryEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ImageSearchHistorySheet(providerId: widget.providerId),
    );
    if (entry == null || !mounted || widget.sharedPath != sharedPath) return;
    setState(() => _shownHistory = entry);
    context.read<ImageSearchCubit>().restoreHistory(entry);
    _showTop();
  }

  @override
  Widget build(BuildContext context) => CalmPageScaffold(
    title: t.imageSearch.title,
    maxContentWidth: 880,
    actions: [
      CalmIconButton(
        icon: Icons.history,
        tooltip: t.imageSearch.history,
        onPressed: _openHistory,
      ),
    ],
    body: BlocBuilder<ImageSearchCubit, ImageSearchState>(
      builder: (context, state) {
        final cubit = context.read<ImageSearchCubit>();
        final preview = state.image?.bytes ?? _shownHistory?.thumbnail;
        return ListView(
          controller: _scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.imageSearch.hint),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(t.imageSearch.select),
            ),
            if (preview != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Image.memory(preview, height: 150, fit: BoxFit.contain),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.imageSearch.strict),
              value: state.strict,
              onChanged: cubit.busy
                  ? null
                  : (value) => cubit.configure(strict: value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.imageSearch.resize),
              value: state.resize,
              onChanged: cubit.busy
                  ? null
                  : (value) => cubit.configure(resize: value),
            ),
            if (cubit.busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(switch (state.phase) {
                ImageSearchPhase.preparing => t.imageSearch.preparing,
                ImageSearchPhase.uploading => t.imageSearch.uploading,
                ImageSearchPhase.queued => t.imageSearch.queued,
                _ => t.imageSearch.running,
              }),
              TextButton(
                onPressed: cubit.cancel,
                child: Text(t.imageSearch.cancel),
              ),
            ],
            if (state.error != null)
              Text(
                state.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (!cubit.busy && state.image != null)
              TextButton.icon(
                onPressed: cubit.retry,
                icon: const Icon(Icons.refresh),
                label: Text(
                  state.jobId == null ? t.discover.search : t.imageSearch.retry,
                ),
              ),
            if (state.partial) Text(t.imageSearch.partial),
            for (final warning in state.warnings) Text(warning),
            if (state.phase == ImageSearchPhase.completed &&
                state.items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(t.imageSearch.empty),
              ),
            for (final item in state.items)
              _result(context, item, state.strict),
          ],
        );
      },
    ),
  );

  Widget _result(
    BuildContext context,
    ImageSearchItem item,
    bool strict,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.thumbnailUrl.isNotEmpty) ...[
            CoverWidget(
              fileServer: item.thumbnailUrl,
              path: item.thumbnailUrl,
              id: item.id,
              pictureType: PictureType.cover,
              from: widget.providerId,
              width: 84,
              height: 112,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${item.sourceName} · ${item.score.toStringAsFixed(1)}%${item.pageNo == null ? '' : ' · P${item.pageNo}'}',
                ),
                if (item.language.isNotEmpty)
                  Chip(
                    label: Text(_languageLabel(context, item.language)),
                    visualDensity: VisualDensity.compact,
                  ),
                if (item.score < (strict ? 35 : 45))
                  Text(t.imageSearch.lowScore),
                Wrap(
                  spacing: 8,
                  children: [
                    if (item.pluginId != null)
                      TextButton(
                        onPressed: () => _openDetail(item),
                        child: Text(t.imageSearch.detail),
                      ),
                    if (item.sourceUrl.isNotEmpty)
                      TextButton(
                        onPressed: () => context.pushRoute(
                          WebViewRoute(info: [item.title, item.sourceUrl]),
                        ),
                        child: Text(t.imageSearch.website),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _openDetail(ImageSearchItem item) async {
    final pluginId = item.pluginId;
    if (pluginId == null || item.comicId == null) return;
    if (PluginRegistryService.I.getByUuid(pluginId)?.isActive == true) {
      await context.pushRoute(
        ComicInfoRoute(
          comicId: item.comicId!,
          from: pluginId,
          type: ComicEntryType.normal,
          extern: item.extern,
        ),
      );
      return;
    }
    final install = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.imageSearch.missingPlugin),
        content: Text(t.imageSearch.installHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.imageSearch.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.imageSearch.install),
          ),
        ],
      ),
    );
    if (install == true && mounted) {
      await context.pushRoute(const PluginStoreRoute());
    }
  }
}

String _languageLabel(BuildContext context, String language) {
  final code = language.toLowerCase().split(RegExp('[-_]')).first;
  final labels = switch (code) {
    'zh' || 'chi' || 'zho' || 'chinese' => ('中文', 'Chinese'),
    'ja' || 'jpn' || 'japanese' => ('日语', 'Japanese'),
    'en' || 'eng' || 'english' => ('英语', 'English'),
    'ko' || 'kor' || 'korean' => ('韩语', 'Korean'),
    'es' || 'spa' || 'spanish' => ('西班牙语', 'Spanish'),
    'fr' || 'fra' || 'french' => ('法语', 'French'),
    'ru' || 'rus' || 'russian' => ('俄语', 'Russian'),
    _ => (language, language),
  };
  return Localizations.localeOf(context).languageCode == 'zh'
      ? labels.$1
      : labels.$2;
}
