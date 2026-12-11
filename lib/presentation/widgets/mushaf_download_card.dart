import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/mushaf_download_provider.dart';

Future<void> showMushafDownloadSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _MushafDownloadSheet(),
  );
}

/// Settings card that makes the whole-mushaf download discoverable.
class MushafDownloadCard extends StatelessWidget {
  const MushafDownloadCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(padding: EdgeInsets.all(16), child: _DownloadPanel()),
    );
  }
}

class _MushafDownloadSheet extends StatelessWidget {
  const _MushafDownloadSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: const _DownloadPanel(showHeading: true),
      ),
    );
  }
}

class _DownloadPanel extends ConsumerWidget {
  const _DownloadPanel({this.showHeading = false});

  final bool showHeading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(mushafDownloadProvider);
    final state = async.value;
    final isComplete = state?.isComplete ?? false;
    final isDownloading = state?.isDownloading ?? false;
    final isCancelling = state?.isCancelling ?? false;
    final isDeleting = state?.isDeleting ?? false;
    final progress = state?.progress ?? 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading) ...[
          Text(
            'Mushaf offline',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Unduh seluruh teks mushaf sekali agar semua 604 halaman bisa '
            'dibuka tanpa internet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
        ],
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isComplete
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isComplete
                    ? Icons.offline_pin_rounded
                    : Icons.download_for_offline_outlined,
                color: isComplete
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isComplete ? 'Mushaf siap offline' : 'Unduhan teks mushaf',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isComplete
                        ? 'Semua 604 halaman dapat dibaca tanpa internet.'
                        : (state?.statusLabel ?? 'Memuat status unduhan…'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: state?.error != null
                          ? scheme.error
                          : scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (state != null &&
            (progress > 0 || isDownloading || isCancelling)) ...[
          const SizedBox(height: 14),
          Semantics(
            label: 'Progres unduhan mushaf',
            value:
                '${state.downloadedCount} dari '
                '${MushafDownloadState.totalSurahs} surah, ${state.percent} persen',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: isComplete ? 1 : progress,
                minHeight: 7,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${state.downloadedCount} / ${MushafDownloadState.totalSurahs} '
            'surah • ${state.percent}%',
            textAlign: TextAlign.right,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (state?.error != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, size: 18, color: scheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state!.error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onErrorContainer,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!isComplete && !isDeleting) ...[
          const SizedBox(height: 16),
          if (isDownloading)
            OutlinedButton.icon(
              onPressed: () =>
                  ref.read(mushafDownloadProvider.notifier).cancel(),
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: const Text('Batalkan unduhan'),
            )
          else if (isCancelling)
            const FilledButton(onPressed: null, child: Text('Menghentikan…'))
          else
            FilledButton.icon(
              onPressed: state == null
                  ? null
                  : () => unawaited(
                      ref.read(mushafDownloadProvider.notifier).startOrResume(),
                    ),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                (state?.downloadedCount ?? 0) > 0
                    ? 'Lanjutkan unduhan'
                    : 'Unduh semua mushaf',
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Unduhan berjalan per surah. Surah yang sudah selesai tetap '
            'tersimpan meskipun unduhan dibatalkan.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
        if (!isDownloading &&
            !isCancelling &&
            (state?.downloadedCount ?? 0) > 0) ...[
          const SizedBox(height: 12),
          if (isDeleting)
            OutlinedButton.icon(
              onPressed: null,
              icon: const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              label: Text('Menghapus unduhan…'),
            )
          else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
              onPressed: state == null
                  ? null
                  : () => _confirmDelete(context, ref, state.downloadedCount),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Hapus unduhan mushaf'),
            ),
        ],
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    int surahCount,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus unduhan mushaf?'),
        content: Text(
          'Teks $surahCount surah yang tersimpan offline akan dihapus dari '
          'perangkat untuk menghemat ruang. Halaman mushaf tetap bisa dibaca '
          'setelah terhubung ke internet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(mushafDownloadProvider.notifier).deleteDownload();
    }
  }
}
