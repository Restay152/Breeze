import 'package:material_ui/material_ui.dart';
import 'package:zephyr/i18n/strings.g.dart';
import 'package:zephyr/page/image_search/service/image_search_history.dart';
import 'package:zephyr/widgets/toast.dart';

class ImageSearchHistorySheet extends StatefulWidget {
  const ImageSearchHistorySheet({super.key, required this.providerId});

  final String providerId;

  @override
  State<ImageSearchHistorySheet> createState() =>
      _ImageSearchHistorySheetState();
}

class _ImageSearchHistorySheetState extends State<ImageSearchHistorySheet> {
  final _store = ImageSearchHistoryStore.instance;
  late var _entries = _store.load(widget.providerId);
  bool _deleting = false;

  Future<void> _delete({String? jobId}) async {
    if (_deleting) return;
    if (jobId == null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.imageSearch.historyClear),
          content: Text(t.imageSearch.historyClearConfirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.imageSearch.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.common.clear),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || _deleting) return;
    }
    setState(() => _deleting = true);
    try {
      await _store.delete(widget.providerId, jobId: jobId);
      if (mounted) setState(() => _entries = _store.load(widget.providerId));
    } catch (_) {
      if (mounted) showErrorToast(t.imageSearch.historyDeleteFailed);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.sizeOf(context).height * .7,
    child: FutureBuilder<List<ImageSearchHistoryEntry>>(
      future: _entries,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <ImageSearchHistoryEntry>[];
        return Column(
          children: [
            ListTile(
              title: Text(
                t.imageSearch.history,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              trailing: entries.isNotEmpty
                  ? TextButton(
                      onPressed: _deleting ? null : () => _delete(),
                      child: Text(t.imageSearch.historyClear),
                    )
                  : null,
            ),
            Expanded(
              child: switch (snapshot.connectionState) {
                ConnectionState.waiting => const Center(
                  child: CircularProgressIndicator(),
                ),
                _ when snapshot.hasError => Center(
                  child: Text(t.imageSearch.historyLoadFailed),
                ),
                _ when entries.isEmpty => Center(
                  child: Text(t.imageSearch.historyEmpty),
                ),
                _ => ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final thumb = entry.thumbnail;
                    final date = entry.completedAt.toLocal();
                    final local = MaterialLocalizations.of(context);
                    final timestamp =
                        '${local.formatCompactDate(date)} ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
                    return ListTile(
                      leading: thumb == null
                          ? const Icon(Icons.image_outlined)
                          : Image.memory(
                              thumb,
                              width: 52,
                              height: 52,
                              fit: BoxFit.cover,
                            ),
                      title: Text(
                        entry.items.firstOrNull?.title ??
                            t.imageSearch.historyNoMatches,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '$timestamp · ${t.imageSearch.historyCount(count: entry.items.length)}',
                      ),
                      onTap: _deleting
                          ? null
                          : () => Navigator.pop(context, entry),
                      trailing: IconButton(
                        tooltip: t.common.delete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _deleting
                            ? null
                            : () => _delete(jobId: entry.jobId),
                      ),
                    );
                  },
                ),
              },
            ),
          ],
        );
      },
    ),
  );
}
