import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/error/failure.dart';
import 'core_providers.dart';

/// Download state for the whole mushaf text. The bundled page index is always
/// on disk, so caching every surah makes all 604 pages readable offline.
class MushafDownloadState {
  const MushafDownloadState({
    this.downloaded = const {},
    this.isDownloading = false,
    this.isCancelling = false,
    this.isDeleting = false,
    this.activeSurah,
    this.error,
  });

  static const int totalSurahs = 114;

  final Set<int> downloaded;
  final bool isDownloading;
  final bool isCancelling;
  final bool isDeleting;

  /// Surah currently being fetched, if any.
  final int? activeSurah;
  final String? error;

  int get downloadedCount => downloaded.length;

  double get progress =>
      (downloadedCount / totalSurahs).clamp(0.0, 1.0).toDouble();

  int get percent => (progress * 100).round();

  bool get isComplete => downloadedCount >= totalSurahs;

  String get statusLabel {
    if (isDeleting) return 'Menghapus unduhan…';
    if (error != null) return 'Unduhan terhenti';
    if (isComplete) return 'Mushaf offline siap';
    if (isCancelling) return 'Menghentikan unduhan…';
    if (isDownloading) {
      final active = activeSurah;
      return active == null
          ? 'Menyiapkan unduhan…'
          : 'Mengunduh surah $active dari $totalSurahs ($percent%)';
    }
    if (downloadedCount == 0) return 'Belum diunduh';
    return 'Terunduh $downloadedCount dari $totalSurahs surah ($percent%)';
  }

  MushafDownloadState copyWith({
    Set<int>? downloaded,
    bool? isDownloading,
    bool? isCancelling,
    bool? isDeleting,
    int? activeSurah,
    bool clearActiveSurah = false,
    String? error,
    bool clearError = false,
  }) {
    return MushafDownloadState(
      downloaded: downloaded ?? this.downloaded,
      isDownloading: isDownloading ?? this.isDownloading,
      isCancelling: isCancelling ?? this.isCancelling,
      isDeleting: isDeleting ?? this.isDeleting,
      activeSurah: clearActiveSurah ? null : (activeSurah ?? this.activeSurah),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class MushafDownloadNotifier extends AsyncNotifier<MushafDownloadState> {
  bool _running = false;
  bool _deleting = false;
  bool _cancelRequested = false;
  bool _disposed = false;

  @override
  Future<MushafDownloadState> build() async {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _cancelRequested = true;
    });
    final downloaded = ref
        .read(mushafDownloadRepositoryProvider)
        .downloadedSurahs();
    return MushafDownloadState(downloaded: downloaded);
  }

  /// Downloads every surah that is not stored yet. Each finished surah is
  /// marked immediately, so stopping and starting again resumes from there.
  Future<void> startOrResume() async {
    if (_running || _deleting) return;

    final current = state.value;
    if (current == null || current.isComplete) return;

    _running = true;
    _cancelRequested = false;
    state = AsyncData(
      current.copyWith(
        isDownloading: true,
        isCancelling: false,
        clearActiveSurah: true,
        clearError: true,
      ),
    );

    for (var surah = 1; surah <= MushafDownloadState.totalSurahs; surah++) {
      if (_cancelRequested) break;

      final latest = state.value ?? current;
      if (latest.downloaded.contains(surah)) continue;

      state = AsyncData(latest.copyWith(activeSurah: surah));

      try {
        final detail = await ref
            .read(quranRepositoryProvider)
            .getSurahDetail(surah, forceRefresh: true);
        if (detail.ayahs.isEmpty) {
          throw Failure(
            'Surah $surah tidak memiliki teks yang bisa disimpan.',
            kind: FailureKind.parse,
          );
        }
        await ref.read(mushafDownloadRepositoryProvider).markDownloaded(surah);
        if (_disposed) return;

        final afterFetch = state.value ?? latest;
        final next = afterFetch.copyWith(
          downloaded: {...afterFetch.downloaded, surah},
        );
        state = AsyncData(
          _cancelRequested ? next.copyWith(clearActiveSurah: true) : next,
        );
      } catch (error) {
        if (_disposed) return;
        final afterError = state.value ?? latest;
        if (_cancelRequested) {
          state = AsyncData(
            afterError.copyWith(
              isDownloading: false,
              isCancelling: false,
              clearActiveSurah: true,
            ),
          );
          _running = false;
          return;
        }
        state = AsyncData(
          afterError.copyWith(
            isDownloading: false,
            isCancelling: false,
            clearActiveSurah: true,
            error: error is Failure
                ? error.message
                : 'Unduhan mushaf terhenti. Periksa koneksi lalu lanjutkan.',
          ),
        );
        _running = false;
        return;
      }
    }

    if (_disposed) return;
    final latest = state.value ?? current;
    state = AsyncData(
      latest.copyWith(
        isDownloading: false,
        isCancelling: false,
        clearActiveSurah: true,
        clearError: true,
      ),
    );
    _running = false;
  }

  /// Removes cached Quran text and the offline markers. The next page load
  /// needs a connection until the mushaf is downloaded again.
  Future<void> deleteDownload() async {
    if (_running || _deleting) return;
    final current = state.value;
    if (current == null || current.downloadedCount == 0) return;

    _deleting = true;
    state = AsyncData(
      current.copyWith(
        isDownloading: false,
        isCancelling: false,
        isDeleting: true,
        clearActiveSurah: true,
        clearError: true,
      ),
    );

    try {
      await ref.read(quranRepositoryProvider).deleteOfflineMushaf();
      if (_disposed) return;
      state = AsyncData(const MushafDownloadState());
    } catch (error) {
      if (_disposed) return;
      state = AsyncData(
        current.copyWith(
          isDeleting: false,
          error: error is Failure
              ? error.message
              : 'Unduhan offline tidak dapat dihapus. Coba lagi.',
        ),
      );
    } finally {
      _deleting = false;
    }
  }

  /// Stops after the surah currently in flight. Completed surahs stay stored.
  void cancel() {
    if (!_running) return;
    _cancelRequested = true;
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        isDownloading: false,
        isCancelling: true,
        clearActiveSurah: true,
      ),
    );
  }
}

final AsyncNotifierProvider<MushafDownloadNotifier, MushafDownloadState>
mushafDownloadProvider =
    AsyncNotifierProvider<MushafDownloadNotifier, MushafDownloadState>(
      MushafDownloadNotifier.new,
    );
