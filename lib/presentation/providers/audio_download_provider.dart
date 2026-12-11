import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error/failure.dart';
import '../../data/repositories/audio_download_repository.dart';
import '../../domain/entities/reciter.dart';
import 'core_providers.dart';

enum AudioDownloadScope { surah, juz, all }

class AudioDownloadJob {
  const AudioDownloadJob({
    required this.reciter,
    required this.title,
    required this.scope,
    required this.totalFiles,
    this.completedFiles = 0,
    this.isPaused = false,
    this.isCancelled = false,
    this.currentSurah,
    this.currentAyah,
  });

  final Reciter reciter;
  final String title;
  final AudioDownloadScope scope;
  final int totalFiles;
  final int completedFiles;
  final bool isPaused;
  final bool isCancelled;
  final int? currentSurah;
  final int? currentAyah;

  bool get isFinished => !isCancelled && completedFiles >= totalFiles;

  bool get isActive => !isFinished && !isCancelled;

  double get progress =>
      totalFiles == 0 ? 0 : (completedFiles / totalFiles).clamp(0.0, 1.0);

  int get percent => (progress * 100).round();

  String get statusLabel {
    if (isCancelled) return 'Dibatalkan';
    if (isFinished) return 'Selesai';
    if (isPaused) return 'Dijeda';
    final surah = currentSurah;
    if (surah == null) return 'Menyiapkan unduhan…';
    return 'Mengunduh surah $surah ayat $currentAyah';
  }

  AudioDownloadJob copyWith({
    int? completedFiles,
    bool? isPaused,
    bool? isCancelled,
    int? currentSurah,
    int? currentAyah,
  }) {
    return AudioDownloadJob(
      reciter: reciter,
      title: title,
      scope: scope,
      totalFiles: totalFiles,
      completedFiles: completedFiles ?? this.completedFiles,
      isPaused: isPaused ?? this.isPaused,
      isCancelled: isCancelled ?? this.isCancelled,
      currentSurah: currentSurah ?? this.currentSurah,
      currentAyah: currentAyah ?? this.currentAyah,
    );
  }
}

class AudioDownloadState {
  const AudioDownloadState({this.paths = const {}, this.job, this.error});

  /// `reciter:surah:ayah` -> absolute file path.
  final Map<String, String> paths;
  final AudioDownloadJob? job;
  final String? error;

  String? pathFor(String reciterId, int surahNumber, int ayahNumber) {
    return paths[AudioDownloadRepository.keyFor(
      reciterId,
      surahNumber,
      ayahNumber,
    )];
  }

  bool isSurahDownloaded(String reciterId, int surahNumber, int ayahCount) {
    if (ayahCount <= 0) return false;
    for (var ayah = 1; ayah <= ayahCount; ayah++) {
      if (pathFor(reciterId, surahNumber, ayah) == null) return false;
    }
    return true;
  }

  int fileCountForReciter(String reciterId) {
    final prefix = '$reciterId:';
    return paths.keys.where((key) => key.startsWith(prefix)).length;
  }

  AudioDownloadState copyWith({
    Map<String, String>? paths,
    AudioDownloadJob? job,
    bool clearJob = false,
    String? error,
    bool clearError = false,
  }) {
    return AudioDownloadState(
      paths: paths ?? this.paths,
      job: clearJob ? null : (job ?? this.job),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AudioDownloadNotifier extends AsyncNotifier<AudioDownloadState> {
  List<AudioDownloadItem> _queue = const [];
  int _cursor = 0;
  bool _running = false;
  bool _paused = false;
  bool _cancelRequested = false;
  bool _disposed = false;
  Completer<void>? _resumeCompleter;

  @override
  Future<AudioDownloadState> build() async {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _resumeCompleter?.complete();
    });
    final paths = await ref.read(audioDownloadRepositoryProvider).load();
    return AudioDownloadState(paths: paths);
  }

  /// Starts a bulk download. Existing files in the selection are counted as
  /// complete and skipped, so pausing or cancelling never loses them.
  Future<void> startDownload({
    required Reciter reciter,
    required String title,
    required AudioDownloadScope scope,
    required List<AudioDownloadItem> items,
  }) async {
    if (_running || items.isEmpty) return;
    final current = state.value;
    if (current == null) return;

    final existing = items.where((item) {
      return current.pathFor(reciter.id, item.surahNumber, item.ayahNumber) !=
          null;
    }).length;

    _queue = List.unmodifiable(items);
    _cursor = 0;
    _cancelRequested = false;
    _paused = false;
    state = AsyncData(
      current.copyWith(
        job: AudioDownloadJob(
          reciter: reciter,
          title: title,
          scope: scope,
          totalFiles: items.length,
          completedFiles: existing,
        ),
        clearError: true,
      ),
    );

    await _runJob();
  }

  /// Kept for the per-surah download control in the reader's reciter sheet.
  Future<void> downloadSurah({
    required Reciter reciter,
    required int surahNumber,
    required List<String> audioUrls,
    String? title,
  }) {
    return startDownload(
      reciter: reciter,
      title: title ?? 'Surah $surahNumber',
      scope: AudioDownloadScope.surah,
      items: [
        for (var index = 0; index < audioUrls.length; index++)
          AudioDownloadItem(
            url: audioUrls[index],
            surahNumber: surahNumber,
            ayahNumber: index + 1,
          ),
      ],
    );
  }

  Future<void> _runJob() async {
    if (_running) return;
    final initial = state.value;
    final initialJob = initial?.job;
    if (initial == null || initialJob == null) return;
    if (initialJob.isCancelled || initialJob.isFinished) return;

    _running = true;
    _paused = false;
    _cancelRequested = false;
    state = AsyncData(
      initial.copyWith(
        job: initialJob.copyWith(isPaused: false, isCancelled: false),
        clearError: true,
      ),
    );

    while (_cursor < _queue.length) {
      if (_cancelRequested) break;

      if (_paused) {
        final completer = Completer<void>();
        _resumeCompleter = completer;
        await completer.future;
        if (_cancelRequested) break;
        continue;
      }

      final item = _queue[_cursor];
      final key = AudioDownloadRepository.keyFor(
        initialJob.reciter.id,
        item.surahNumber,
        item.ayahNumber,
      );
      final current = state.value ?? initial;
      final currentJob = current.job;
      if (currentJob == null) break;

      if (current.paths.containsKey(key)) {
        _cursor++;
        continue;
      }

      state = AsyncData(
        current.copyWith(
          job: currentJob.copyWith(
            currentSurah: item.surahNumber,
            currentAyah: item.ayahNumber,
          ),
        ),
      );

      try {
        final path = await ref
            .read(audioDownloadRepositoryProvider)
            .downloadItem(reciter: initialJob.reciter, item: item);
        if (_disposed) return;

        _cursor++;
        final latest = state.value ?? initial;
        final latestJob = latest.job;
        if (latestJob == null) break;
        state = AsyncData(
          latest.copyWith(
            paths: {...latest.paths, key: path},
            job: latestJob.copyWith(
              completedFiles: latestJob.completedFiles + 1,
              currentSurah: item.surahNumber,
              currentAyah: item.ayahNumber,
            ),
          ),
        );
      } catch (error) {
        if (_disposed) return;
        _running = false;
        final latest = state.value ?? initial;
        final latestJob = latest.job;
        if (_cancelRequested) {
          state = AsyncData(
            latest.copyWith(
              job: latestJob?.copyWith(isPaused: false, isCancelled: true),
            ),
          );
          return;
        }
        state = AsyncData(
          latest.copyWith(
            job: latestJob?.copyWith(isPaused: true),
            error: error is Failure
                ? error.message
                : 'Unduhan audio terhenti. Periksa koneksi lalu lanjutkan.',
          ),
        );
        return;
      }
    }

    if (_disposed) return;
    _running = false;
    _paused = false;
    final latest = state.value ?? initial;
    final latestJob = latest.job;
    state = AsyncData(
      latest.copyWith(
        job: latestJob?.copyWith(
          isPaused: false,
          isCancelled: _cancelRequested || (latestJob.isCancelled),
        ),
      ),
    );
  }

  void pause() {
    if (!_running || _paused) return;
    _paused = true;
    final current = state.value;
    final job = current?.job;
    if (current == null || job == null) return;
    state = AsyncData(current.copyWith(job: job.copyWith(isPaused: true)));
  }

  Future<void> resume() async {
    final current = state.value;
    final job = current?.job;
    if (current == null || job == null || !job.isActive) return;

    if (_running) {
      if (!_paused) return;
      _paused = false;
      state = AsyncData(
        current.copyWith(job: job.copyWith(isPaused: false), clearError: true),
      );
      _resumeCompleter?.complete();
      _resumeCompleter = null;
      return;
    }

    // A failed file leaves the job paused so it can be retried.
    unawaited(_runJob());
  }

  void cancel() {
    final current = state.value;
    final job = current?.job;
    if (current == null || job == null || !job.isActive) return;

    _cancelRequested = true;
    _paused = false;
    _resumeCompleter?.complete();
    _resumeCompleter = null;
    state = AsyncData(
      current.copyWith(
        job: job.copyWith(isPaused: false, isCancelled: true),
        clearError: true,
      ),
    );
  }

  Future<void> deleteReciter(Reciter reciter) async {
    final current = state.value;
    if (current == null) return;
    final job = current.job;
    if (_running || (job?.reciter.id == reciter.id && job?.isActive == true)) {
      return;
    }

    try {
      await ref.read(audioDownloadRepositoryProvider).deleteReciter(reciter);
    } catch (_) {
      return;
    }
    if (_disposed) return;

    final prefix = '${reciter.id}:';
    final paths = {
      for (final entry in current.paths.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    state = AsyncData(
      current.copyWith(
        paths: paths,
        clearJob: job?.reciter.id == reciter.id,
        clearError: true,
      ),
    );
  }

  Future<void> deleteSurah({
    required Reciter reciter,
    required int surahNumber,
  }) async {
    final current = state.value;
    if (current == null) return;
    final job = current.job;
    if (_running) return;

    try {
      await ref
          .read(audioDownloadRepositoryProvider)
          .deleteSurah(reciter: reciter, surahNumber: surahNumber);
    } catch (_) {
      return;
    }
    if (_disposed) return;

    final prefix = '${reciter.id}:$surahNumber:';
    final paths = {
      for (final entry in current.paths.entries)
        if (!entry.key.startsWith(prefix)) entry.key: entry.value,
    };
    state = AsyncData(
      current.copyWith(
        paths: paths,
        clearJob: job?.reciter.id == reciter.id,
        clearError: true,
      ),
    );
  }
}

final AsyncNotifierProvider<AudioDownloadNotifier, AudioDownloadState>
audioDownloadsProvider =
    AsyncNotifierProvider<AudioDownloadNotifier, AudioDownloadState>(
      AudioDownloadNotifier.new,
    );
