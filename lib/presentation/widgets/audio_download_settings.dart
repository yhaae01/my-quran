import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/audio_download_repository.dart';
import '../../domain/entities/juz.dart';
import '../../domain/entities/reading_progress.dart';
import '../../domain/entities/reciter.dart';
import '../../domain/entities/surah.dart';
import '../providers/audio_download_provider.dart';
import '../providers/quran_providers.dart';
import '../providers/settings_providers.dart';
import 'reciter_sheet.dart';

/// Rough size of one partial-audio ayah at the CDN's bitrate. Used only for
/// the pre-download estimate; the progress itself counts real files.
const int estimatedAyahAudioBytes = 80 * 1024;

String formatAudioSize(int bytes) {
  const megabyte = 1024 * 1024;
  if (bytes >= 1024 * megabyte) {
    return '${(bytes / (1024 * megabyte)).toStringAsFixed(1)} GB';
  }
  return '${(bytes / megabyte).ceil()} MB';
}

class MurottalDownloadCard extends ConsumerStatefulWidget {
  const MurottalDownloadCard({super.key});

  @override
  ConsumerState<MurottalDownloadCard> createState() =>
      _MurottalDownloadCardState();
}

class _MurottalDownloadCardState extends ConsumerState<MurottalDownloadCard> {
  AudioDownloadScope _scope = AudioDownloadScope.surah;
  final Set<int> _selectedSurahs = {1};
  int _selectedJuz = 1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reciter = ref.watch(
      settingsProvider.select((settings) => settings.reciter),
    );
    final downloadsAsync = ref.watch(audioDownloadsProvider);
    final downloads = downloadsAsync.value;
    final job = downloads?.job;
    final isJobActive = job?.isActive ?? false;
    final surahNames = {
      for (final surah in ref.watch(surahListProvider).value ?? const <Surah>[])
        surah.number: surah.latinName,
    };
    final selectedCount = _selectedVerseCount;
    final estimateBytes = selectedCount * estimatedAyahAudioBytes;

    String nameFor(int surah) {
      return surahNames[surah] ?? 'Surah $surah';
    }

    ref.listen<AsyncValue<AudioDownloadState>>(audioDownloadsProvider, (
      previous,
      next,
    ) {
      final error = next.value?.error;
      if (error == null || error == previous?.value?.error) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    });

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Unduh murottal',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Pilih qori, lalu unduh sebagian atau seluruh audio untuk '
              'diputar tanpa internet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: scheme.primaryContainer,
                child: Text(
                  reciter.id,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(
                reciter.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                isJobActive
                    ? job?.reciter.id == reciter.id
                          ? 'Unduhan berjalan untuk qori ini'
                          : 'Unduhan qori ${job?.reciter.name} sedang berjalan'
                    : 'Qori tujuan • ketuk untuk mengganti',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: isJobActive ? null : () => showReciterSheet(context),
            ),
            const SizedBox(height: 6),
            Text(
              'Cakupan unduhan',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<AudioDownloadScope>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: AudioDownloadScope.surah,
                  icon: Icon(Icons.menu_book_outlined, size: 18),
                  label: Text('Surat'),
                ),
                ButtonSegment(
                  value: AudioDownloadScope.juz,
                  icon: Icon(Icons.layers_outlined, size: 18),
                  label: Text('Per Juz'),
                ),
                ButtonSegment(
                  value: AudioDownloadScope.all,
                  icon: Icon(Icons.library_music_outlined, size: 18),
                  label: Text('Semua'),
                ),
              ],
              selected: {_scope},
              onSelectionChanged: isJobActive
                  ? null
                  : (selection) => setState(() => _scope = selection.first),
            ),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: switch (_scope) {
                AudioDownloadScope.surah => _buildSurahPicker(
                  theme,
                  scheme,
                  isJobActive,
                  nameFor,
                ),
                AudioDownloadScope.juz => _buildJuzPicker(
                  theme,
                  scheme,
                  isJobActive,
                ),
                AudioDownloadScope.all => _buildAllScope(theme, scheme),
              },
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.storage_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selectedCount == 0
                              ? 'Belum ada berkas dipilih'
                              : '$selectedCount berkas • '
                                    '± ${formatAudioSize(estimateBytes)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Perkiraan ukuran unduhan sebelum dimulai.',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: isJobActive || selectedCount == 0 || downloads == null
                  ? null
                  : () => unawaited(_start(reciter, nameFor)),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                isJobActive ? 'Unduhan sedang berjalan' : 'Mulai unduh',
              ),
            ),
            if (job != null) ...[
              const SizedBox(height: 16),
              _JobPanel(
                job: job,
                error: downloads?.error,
                onPause: () =>
                    ref.read(audioDownloadsProvider.notifier).pause(),
                onResume: () =>
                    ref.read(audioDownloadsProvider.notifier).resume(),
                onCancel: () =>
                    ref.read(audioDownloadsProvider.notifier).cancel(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSurahPicker(
    ThemeData theme,
    ColorScheme scheme,
    bool isJobActive,
    String Function(int surah) nameFor,
  ) {
    final selected = _selectedSurahs.toList()..sort();
    final summary = selected.isEmpty
        ? 'Belum ada surat dipilih'
        : selected.length <= 3
        ? selected.map(nameFor).join(', ')
        : '${selected.take(2).map(nameFor).join(', ')} +'
              '${selected.length - 2} lainnya';

    return Row(
      key: const ValueKey(AudioDownloadScope.surah),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unduh Surat Ini / Pilihan',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: isJobActive ? null : () => unawaited(_pickSurahs(nameFor)),
          child: const Text('Pilih'),
        ),
      ],
    );
  }

  Widget _buildJuzPicker(
    ThemeData theme,
    ColorScheme scheme,
    bool isJobActive,
  ) {
    return Row(
      key: const ValueKey(AudioDownloadScope.juz),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Juz $_selectedJuz',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${juzVerseCount(_selectedJuz)} ayat',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: isJobActive ? null : () => unawaited(_pickJuz()),
          child: const Text('Pilih juz'),
        ),
      ],
    );
  }

  Widget _buildAllScope(ThemeData theme, ColorScheme scheme) {
    return Row(
      key: const ValueKey(AudioDownloadScope.all),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unduh Semua Murottal',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '114 surat • $totalQuranVerses ayat',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  int get _selectedVerseCount {
    switch (_scope) {
      case AudioDownloadScope.surah:
        return _selectedSurahs.fold(
          0,
          (total, surah) => total + surahVerseCounts[surah - 1],
        );
      case AudioDownloadScope.juz:
        return juzVerseCount(_selectedJuz);
      case AudioDownloadScope.all:
        return totalQuranVerses;
    }
  }

  Future<void> _pickSurahs(String Function(int surah) nameFor) async {
    final selection = await showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _SurahPickerSheet(selected: _selectedSurahs, nameFor: nameFor),
    );
    if (selection == null || !mounted) return;
    setState(() {
      _selectedSurahs
        ..clear()
        ..addAll(selection);
    });
  }

  Future<void> _pickJuz() async {
    final selected = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pilih juz'),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: ListView.builder(
            itemCount: 30,
            itemBuilder: (context, index) {
              final juz = index + 1;
              final isSelected = juz == _selectedJuz;
              return ListTile(
                selected: isSelected,
                leading: CircleAvatar(radius: 16, child: Text('$juz')),
                title: Text('Juz $juz'),
                subtitle: Text('${juzVerseCount(juz)} ayat'),
                trailing: isSelected
                    ? Icon(
                        Icons.check_circle,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(dialogContext).pop(juz),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    setState(() => _selectedJuz = selected);
  }

  Future<void> _start(
    Reciter reciter,
    String Function(int surah) nameFor,
  ) async {
    final items = <AudioDownloadItem>[];
    final scope = _scope;

    switch (scope) {
      case AudioDownloadScope.surah:
        for (final surah in (_selectedSurahs.toList()..sort())) {
          for (var ayah = 1; ayah <= surahVerseCounts[surah - 1]; ayah++) {
            items.add(
              AudioDownloadItem(
                url: reciter.audioUrlFor(surah, ayah),
                surahNumber: surah,
                ayahNumber: ayah,
              ),
            );
          }
        }
        break;
      case AudioDownloadScope.juz:
        for (final ref in juzVerseRefs[_selectedJuz - 1]) {
          items.add(
            AudioDownloadItem(
              url: reciter.audioUrlFor(ref.surah, ref.ayah),
              surahNumber: ref.surah,
              ayahNumber: ref.ayah,
            ),
          );
        }
        break;
      case AudioDownloadScope.all:
        for (var surah = 1; surah <= surahVerseCounts.length; surah++) {
          for (var ayah = 1; ayah <= surahVerseCounts[surah - 1]; ayah++) {
            items.add(
              AudioDownloadItem(
                url: reciter.audioUrlFor(surah, ayah),
                surahNumber: surah,
                ayahNumber: ayah,
              ),
            );
          }
        }
        break;
    }

    if (items.isEmpty) return;
    final selected = _selectedSurahs.toList()..sort();
    final title = switch (scope) {
      AudioDownloadScope.surah when selected.length == 1 =>
        'Surah ${nameFor(selected.first)}',
      AudioDownloadScope.surah => '${selected.length} surat pilihan',
      AudioDownloadScope.juz => 'Juz $_selectedJuz',
      AudioDownloadScope.all => 'Semua murottal (114 surat)',
    };

    await ref
        .read(audioDownloadsProvider.notifier)
        .startDownload(
          reciter: reciter,
          title: title,
          scope: scope,
          items: items,
        );
  }
}

class _JobPanel extends StatelessWidget {
  const _JobPanel({
    required this.job,
    required this.error,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
  });

  final AudioDownloadJob job;
  final String? error;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isActive = job.isActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              job.isFinished
                  ? Icons.check_circle_outline
                  : job.isCancelled
                  ? Icons.cancel_outlined
                  : job.isPaused
                  ? Icons.pause_circle_outline
                  : Icons.downloading,
              size: 20,
              color: job.isFinished ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${job.title} • ${job.reciter.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${job.percent}%',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: job.progress, minHeight: 7),
        ),
        const SizedBox(height: 6),
        Text(
          '${job.completedFiles}/${job.totalFiles} berkas • ${job.statusLabel}',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error!,
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
          ),
        ],
        if (isActive) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: job.isPaused ? onResume : onPause,
                  icon: Icon(
                    job.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 18,
                  ),
                  label: Text(job.isPaused ? 'Lanjutkan' : 'Jeda'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                  ),
                  onPressed: onCancel,
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  label: const Text('Batalkan'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class AudioStorageCard extends ConsumerWidget {
  const AudioStorageCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final downloads = ref.watch(audioDownloadsProvider).value;
    final job = downloads?.job;

    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.audio_file_outlined),
            title: const Text('Penyimpanan audio'),
            subtitle: const Text(
              'Hapus murottal per qori untuk mengosongkan ruang perangkat.',
            ),
          ),
          const Divider(height: 1),
          for (var index = 0; index < Reciter.all.length; index++) ...[
            if (index > 0) const Divider(height: 1),
            _StorageTile(
              reciter: Reciter.all[index],
              fileCount:
                  downloads?.fileCountForReciter(Reciter.all[index].id) ?? 0,
              jobActive: job?.isActive == true,
            ),
          ],
          if (downloads == null)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: LinearProgressIndicator(minHeight: 3),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Ukuran penyimpanan adalah perkiraan. Audio terunduh '
                    'otomatis dipakai saat memutar murottal.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageTile extends ConsumerWidget {
  const _StorageTile({
    required this.reciter,
    required this.fileCount,
    required this.jobActive,
  });

  final Reciter reciter;
  final int fileCount;
  final bool jobActive;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final notDownloaded = fileCount == 0;

    return ListTile(
      leading: CircleAvatar(
        radius: 16,
        child: Text(
          reciter.id,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(reciter.name),
      subtitle: Text(
        notDownloaded
            ? 'Belum ada audio terunduh'
            : '$fileCount berkas • ± '
                  '${formatAudioSize(fileCount * estimatedAyahAudioBytes)}',
      ),
      trailing: notDownloaded
          ? null
          : IconButton(
              tooltip: 'Hapus audio ${reciter.name}',
              onPressed: jobActive ? null : () => _confirmDelete(context, ref),
              icon: Icon(
                Icons.delete_outline,
                color: jobActive ? null : theme.colorScheme.error,
              ),
            ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus audio terunduh?'),
        content: Text(
          'Semua audio murottal dari ${reciter.name} ($fileCount berkas) akan '
          'dihapus dari perangkat. Audio bisa diunduh ulang kapan saja.',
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
    if (confirmed != true) return;
    await ref.read(audioDownloadsProvider.notifier).deleteReciter(reciter);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Audio ${reciter.name} dihapus.')));
  }
}

class _SurahPickerSheet extends ConsumerStatefulWidget {
  const _SurahPickerSheet({required this.selected, required this.nameFor});

  final Set<int> selected;
  final String Function(int surah) nameFor;

  @override
  ConsumerState<_SurahPickerSheet> createState() => _SurahPickerSheetState();
}

class _SurahPickerSheetState extends ConsumerState<_SurahPickerSheet> {
  late final Set<int> _selected = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surahList = ref.watch(surahListProvider).value;
    final names = {
      for (final surah in surahList ?? const <Surah>[])
        surah.number: surah.latinName,
    };

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pilih surat',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pilih satu atau beberapa surat untuk diunduh dari qori '
                    'yang aktif.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: surahVerseCounts.length,
                itemBuilder: (context, index) {
                  final number = index + 1;
                  final name = names[number] ?? widget.nameFor(number);
                  return CheckboxListTile(
                    value: _selected.contains(number),
                    title: Text('$number. $name'),
                    subtitle: Text('${surahVerseCounts[index]} ayat'),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _selected.add(number);
                        } else {
                          _selected.remove(number);
                        }
                      });
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          Navigator.of(context).pop(Set.of(_selected)),
                      child: Text(
                        _selected.isEmpty
                            ? 'Terapkan'
                            : 'Terapkan (${_selected.length})',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
