/// Tracks which surah texts are explicitly downloaded for offline mushaf
/// reading. A surah text is enough to compose every page that contains it,
/// because the bundled index supplies the page boundaries.
abstract interface class MushafDownloadRepository {
  Set<int> downloadedSurahs();

  bool isDownloaded(int surahNumber);

  Future<void> markDownloaded(int surahNumber);

  /// Removes every offline download marker, e.g. when freeing storage.
  Future<void> clear();
}
