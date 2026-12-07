import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zephyr/config/router/router.gr.dart';
import 'package:zephyr/i18n/strings.g.dart';
import 'package:zephyr/page/image_search/cubit/image_search_cubit.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/page/image_search/service/image_search_service.dart';
import 'package:zephyr/page/image_search/service/image_share_service.dart';
import 'package:zephyr/plugin/plugin_registry_service.dart';
import 'package:zephyr/type/enum.dart';
import 'package:zephyr/ui/ui.dart';
import 'package:zephyr/widgets/comic_simplify_entry/cover.dart';

@RoutePage()
class ImageSearchPage extends StatelessWidget {
  const ImageSearchPage({super.key, this.providerId, this.sharedPath});
  final String? providerId;
  final String? sharedPath;
  @override
  Widget build(BuildContext context) {
    final source = providerId ?? imageSearchPluginId;
    return BlocProvider(
      create: (_) =>
          ImageSearchCubit(api: PluginImageSearchApi(providerId: source)),
      child: _ImageSearchView(providerId: source, sharedPath: sharedPath),
    );
  }
}

class _ImageSearchView extends StatefulWidget {
  const _ImageSearchView({required this.providerId, this.sharedPath});
  final String providerId;
  final String? sharedPath;
  @override
  State<_ImageSearchView> createState() => _ImageSearchViewState();
}

class _ImageSearchViewState extends State<_ImageSearchView> {
  @override
  void initState() {
    super.initState();
    final path = widget.sharedPath;
    if (path != null) unawaited(_searchShared(path));
  }

  Future<void> _searchShared(String path) async {
    try {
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
      await context.read<ImageSearchCubit>().selectPath(file.path);
    }
  }

  @override
  Widget build(BuildContext context) => CalmPageScaffold(
    title: t.imageSearch.title,
    maxContentWidth: 880,
    body: BlocBuilder<ImageSearchCubit, ImageSearchState>(
      builder: (context, state) {
        final cubit = context.read<ImageSearchCubit>();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.imageSearch.hint),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(t.imageSearch.select),
            ),
            if (state.image != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Image.memory(
                  state.image!.bytes,
                  height: 150,
                  fit: BoxFit.contain,
                ),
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
