import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error/failure.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/ayah.dart';
import '../../domain/entities/mushaf.dart';
import '../../domain/entities/surah.dart';
import '../providers/audio_provider.dart';
import '../providers/bookmark_providers.dart';
import '../providers/connectivity_provider.dart';
import '../providers/mushaf_download_provider.dart';
import '../providers/quran_providers.dart';
import '../providers/reading_progress_providers.dart';
import '../providers/settings_providers.dart';
import '../widgets/bookmark_sheet.dart';
import '../widgets/common_views.dart';
import '../widgets/immersive_reader.dart';
import '../widgets/mushaf_download_card.dart';
import '../widgets/mushaf_page_widget.dart';
import '../widgets/mushaf_style_sheet.dart';
import '../widgets/page_fold_pager.dart';

class MushafReaderPage extends ConsumerStatefulWidget {
  const MushafReaderPage({super.key, this.initialPage = 1});

  final int initialPage;

  @override
  ConsumerState<MushafReaderPage> createState() => _MushafReaderPageState();
}

class _MushafReaderPageState extends ConsumerState<MushafReaderPage> {
  final _pager = PageFoldPagerController();
  late int _currentPage;

  /// Verse tapped on the visible page, awaiting a quick action.
  ({Surah surah, Ayah ayah})? _selected;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage.clamp(1, mushafPageCount).toInt();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_recordProgress(_currentPage));
    });
  }

  /// Feeds the first verse of the visible page to the reading challenge.
  Future<void> _recordProgress(int pageNumber) async {
    final style = ref.read(
      settingsProvider.select((settings) => settings.mushafStyle),
    );
    try {
      final page = await ref.read(
        mushafPageProvider(MushafPageQuery(style: style, page: pageNumber))
            .future,
      );
      if (page.ayahs.isEmpty) return;
      final ayah = page.ayahs.first;
      var surahName = 'Surah ${ayah.surahNumber}';
      for (final surah in page.surahs) {
        if (surah.number == ayah.surahNumber) {
          surahName = surah.latinName;
          break;
        }
      }
      await ref
          .read(readingProgressProvider.notifier)
          .record(
            surahNumber: ayah.surahNumber,
            ayahNumber: ayah.number,
            surahName: surahName,
          );
    } catch (_) {
      // Progress tracking is best effort; never block page rendering.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = ref.watch(
      settingsProvider.select((settings) => settings.mushafStyle),
    );
    final fontSize = ref.watch(
      settingsProvider.select((settings) => settings.arabicFontSize),
    );
    final fontScale = fontSize / AppSettings.defaultArabicFontSize;
    final download = ref.watch(mushafDownloadProvider).value;
    final offlineReady = download?.isComplete ?? false;
    final downloadStatus = download == null
        ? null
        : download.isCancelling
        ? 'Menghentikan unduhan…'
        : download.isDownloading
        ? 'Mengunduh ${download.downloadedCount}/'
              '${MushafDownloadState.totalSurahs} surah • ${download.percent}%'
        : null;

    final pages = <int, Widget>{
      for (var page = _currentPage - 1; page <= _currentPage + 1; page++)
        if (page >= 1 && page <= mushafPageCount)
          page - 1: _buildPage(page, style, fontScale),
    };

    return ImmersiveReader(
      builder: (context, immersive, toggleImmersive) => Scaffold(
        appBar: immersive
            ? null
            : AppBar(
                title: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Mushaf'),
                    Text(
                      offlineReady
                          ? '${style.label} • Offline siap'
                          : style.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: offlineReady
                        ? 'Mushaf offline siap'
                        : 'Unduh semua mushaf',
                    onPressed: () => showMushafDownloadSheet(context),
                    icon: Icon(
                      offlineReady
                          ? Icons.offline_pin_outlined
                          : Icons.download_for_offline_outlined,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Gaya mushaf',
                    onPressed: () => showMushafStyleSheet(context),
                    icon: const Icon(Icons.palette_outlined),
                  ),
                  IconButton(
                    tooltip: 'Buka halaman',
                    onPressed: _showJumpDialog,
                    icon: const Icon(Icons.find_in_page_outlined),
                  ),
                  IconButton(
                    tooltip: 'Mode baca penuh',
                    onPressed: toggleImmersive,
                    icon: const Icon(Icons.fullscreen_rounded),
                  ),
                ],
              ),
        body: Stack(
          children: [
            SafeArea(
              top: immersive,
              bottom: false,
              child: Column(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        PageFoldPager(
                          controller: _pager,
                          pageCount: mushafPageCount,
                          initialPage: _currentPage - 1,
                          // Build the neighbours up front so the peek and the
                          // fold never wait on a provider read halfway through
                          // a drag.
                          pageBuilder: (index) =>
                              pages[index] ?? const SizedBox.shrink(),
                          onPageChanged: (index) {
                            setState(() {
                              _currentPage = index + 1;
                              _selected = null;
                            });
                            unawaited(_recordProgress(index + 1));
                          },
                        ),
                        if (_selected != null)
                          Positioned(
                            left: 12,
                            right: 12,
                            // Clear the page badge in immersive mode.
                            bottom: immersive ? 64 : 10,
                            child: _SelectedAyahBar(
                              surah: _selected!.surah,
                              ayah: _selected!.ayah,
                              onBookmark: _bookmarkSelected,
                              onPlay: _playSelected,
                              onCancel: _clearSelection,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!immersive)
                    _PageFooter(
                      currentPage: _currentPage,
                      style: style,
                      downloadProgress: downloadStatus == null
                          ? null
                          : download!.progress,
                      downloadStatus: downloadStatus,
                      onPrevious: _currentPage > 1
                          ? () => _goToPage(_currentPage - 1)
                          : null,
                      onNext: _currentPage < mushafPageCount
                          ? () => _goToPage(_currentPage + 1)
                          : null,
                    ),
                ],
              ),
            ),
            if (immersive)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Center(
                  child: ImmersivePageBadge(
                    label: '$_currentPage / $mushafPageCount',
                    onPrevious: _currentPage > 1
                        ? () => _goToPage(_currentPage - 1)
                        : null,
                    onNext: _currentPage < mushafPageCount
                        ? () => _goToPage(_currentPage + 1)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Renders one mushaf page, resolving the style page asynchronously.
  Widget _buildPage(int pageNumber, MushafStyle style, double fontScale) {
    final query = MushafPageQuery(style: style, page: pageNumber);
    final pageAsync = ref.watch(mushafPageProvider(query));

    final selected = _selected;

    return pageAsync.when(
      data: (page) => MushafPageWidget(
        page: page,
        fontScale: fontScale,
        selectedAyah: selected == null
            ? null
            : (
                surahNumber: selected.ayah.surahNumber,
                verseNumber: selected.ayah.number,
              ),
        onAyahTap: _selectAyah,
        onDismissSelection: _clearSelection,
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) {
        if (_isOfflineFailure(error)) {
          return _OfflinePageNotice(
            pageNumber: pageNumber,
            onRetry: () => ref.invalidate(mushafPageProvider(query)),
            onDownload: _downloadAllMushaf,
          );
        }
        return ErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(mushafPageProvider(query)),
        );
      },
    );
  }

  bool _isOfflineFailure(Object error) {
    return error is Failure &&
        (error.kind == FailureKind.network ||
            error.kind == FailureKind.timeout);
  }

  /// Starts (or resumes) the whole-mushaf download and shows its progress.
  void _downloadAllMushaf() {
    unawaited(ref.read(mushafDownloadProvider.notifier).startOrResume());
    showMushafDownloadSheet(context);
  }

  /// Selects the tapped verse, or clears it when it is already selected.
  void _selectAyah(Surah surah, Ayah ayah) {
    final current = _selected;
    if (current != null &&
        current.ayah.surahNumber == ayah.surahNumber &&
        current.ayah.number == ayah.number) {
      _clearSelection();
      return;
    }
    setState(() => _selected = (surah: surah, ayah: ayah));
  }

  void _clearSelection() {
    if (_selected == null) return;
    setState(() => _selected = null);
  }

  /// Opens the single-bookmark sheet for the selected verse. Saving it also
  /// moves the shared reading position, which mirrors to group challenges.
  Future<void> _bookmarkSelected() async {
    final selected = _selected;
    if (selected == null) return;

    final ayah = selected.ayah;
    final existing = ref.read(
      bookmarkAtProvider((surah: ayah.surahNumber, verse: ayah.number)),
    );
    final style = ref.read(
      settingsProvider.select((settings) => settings.mushafStyle),
    );

    await showBookmarkSheet(
      context,
      surah: selected.surah,
      ayah: ayah,
      existing: existing,
      style: style,
    );
    if (mounted) _clearSelection();
  }

  /// Plays the selected verse through the shared recitation queue.
  Future<void> _playSelected() async {
    final selected = _selected;
    if (selected == null) return;

    final ayah = selected.ayah;
    try {
      final detail = await ref.read(
        surahDetailProvider(ayah.surahNumber).future,
      );
      if (!mounted) return;

      final index = detail.ayahs.indexWhere(
        (item) => item.number == ayah.number,
      );
      if (index < 0) return;

      await ref
          .read(ayahAudioProvider.notifier)
          .toggleAyah(
            detail: detail,
            ayahIndex: index,
            reciter: ref.read(settingsProvider).reciter,
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Audio ayat tidak dapat diputar. Periksa koneksi internet.',
          ),
        ),
      );
    }
  }

  void _goToPage(int page) {
    final target = page.clamp(1, mushafPageCount).toInt();
    if (target == _currentPage) return;
    final index = target - 1;
    if ((target - _currentPage).abs() == 1) {
      _pager.animateToPage(index);
    } else {
      _pager.jumpToPage(index);
    }
  }

  Future<void> _showJumpDialog() async {
    final textController = TextEditingController(text: '$_currentPage');
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          final value = int.tryParse(textController.text);
          if (value != null) Navigator.of(dialogContext).pop(value);
        }

        return AlertDialog(
          title: const Text('Buka halaman'),
          content: TextField(
            controller: textController,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Nomor halaman (1-$mushafPageCount)',
            ),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(onPressed: submit, child: const Text('Buka')),
          ],
        );
      },
    );
    textController.dispose();

    if (!mounted || page == null) return;
    _goToPage(page);
  }
}

/// Floating quick actions for the verse the reader just tapped.
class _SelectedAyahBar extends ConsumerWidget {
  const _SelectedAyahBar({
    required this.surah,
    required this.ayah,
    required this.onBookmark,
    required this.onPlay,
    required this.onCancel,
  });

  final Surah surah;
  final Ayah ayah;
  final VoidCallback onBookmark;
  final VoidCallback onPlay;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final audio = ref.watch(ayahAudioProvider);

    // The shared queue may have advanced to another verse, so only this
    // selected verse counts as "now playing".
    final isCurrent =
        audio.surahNumber == ayah.surahNumber &&
        audio.ayahNumber == ayah.number;
    final isPlaying = isCurrent && audio.isPlaying;
    final isLoading = isCurrent && audio.isLoading;

    return Material(
      elevation: 6,
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isPlaying ? Icons.graphic_eq : Icons.touch_app_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${surah.latinName} • Ayat ${ayah.number}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (isLoading || isPlaying)
                        Text(
                          isLoading ? 'Memuat audio…' : 'Sedang diputar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton(onPressed: onCancel, child: const Text('Batal')),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onBookmark,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text(
                      'Tandai / Lanjutkan Bacaan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: isPlaying || isLoading
                      ? 'Hentikan audio'
                      : 'Putar audio',
                  child: IconButton.filledTonal(
                    onPressed: isPlaying || isLoading
                        ? () => ref.read(ayahAudioProvider.notifier).stop()
                        : onPlay,
                    icon: isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            isPlaying
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when a page cannot be composed because part of its text is missing
/// from the device. It retries by itself when the network comes back or when
/// the whole-mushaf download finishes.
class _OfflinePageNotice extends ConsumerWidget {
  const _OfflinePageNotice({
    required this.pageNumber,
    required this.onRetry,
    required this.onDownload,
  });

  final int pageNumber;
  final VoidCallback onRetry;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    ref.listen(connectivityProvider, (previous, next) {
      final before = previous?.value;
      final after = next.value;
      if (before != null &&
          !hasNetworkConnection(before) &&
          after != null &&
          hasNetworkConnection(after)) {
        onRetry();
      }
    });
    ref.listen(mushafDownloadProvider, (previous, next) {
      final before = previous?.value?.isComplete ?? false;
      final after = next.value?.isComplete ?? false;
      if (!before && after) onRetry();
    });

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.wifi_off_rounded,
                size: 34,
                color: scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Halaman ini belum tersedia offline',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Halaman $pageNumber memuat surah yang belum diunduh. '
              'Sambungkan internet lalu coba lagi, atau unduh seluruh mushaf '
              'agar semua halaman bisa dibaca tanpa jaringan.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onDownload,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Unduh semua mushaf'),
            ),
            const SizedBox(height: 14),
            Text(
              'Kami akan mencoba lagi otomatis saat koneksi kembali.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _PageFooter extends StatelessWidget {
  const _PageFooter({
    required this.currentPage,
    required this.style,
    this.downloadProgress,
    this.downloadStatus,
    this.onPrevious,
    this.onNext,
  });

  final int currentPage;
  final MushafStyle style;
  final double? downloadProgress;
  final String? downloadStatus;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Halaman sebelumnya',
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Halaman $currentPage dari $mushafPageCount',
                      style: theme.textTheme.labelLarge,
                    ),
                    Text(
                      style.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.bookmark_add_outlined,
                          size: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Ketuk ayat untuk memilih & menandai',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (downloadStatus != null) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 150,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: downloadProgress,
                            minHeight: 4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        downloadStatus!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Halaman berikutnya',
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
