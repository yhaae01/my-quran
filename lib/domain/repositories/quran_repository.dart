import '../entities/surah.dart';

abstract interface class QuranRepository {
  Future<List<Surah>> getSurahs({bool forceRefresh = false});

  Future<SurahDetail> getSurahDetail(
    int surahNumber, {
    bool forceRefresh = false,
  });

  /// Deletes cached Quran text and all offline-mushaf markers to free storage.
  Future<void> deleteOfflineMushaf();
}
