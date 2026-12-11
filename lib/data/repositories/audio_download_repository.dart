import '../datasources/audio_file_store.dart';
import '../../domain/entities/reciter.dart';

class AudioDownloadItem {
  const AudioDownloadItem({
    required this.url,
    required this.surahNumber,
    required this.ayahNumber,
  });

  final String url;
  final int surahNumber;
  final int ayahNumber;
}

/// Downloads and indexes per-ayah murottal files for offline playback.
class AudioDownloadRepository {
  AudioDownloadRepository({AudioFileStore? store})
    : _store = store ?? AudioFileStore();

  final AudioFileStore _store;

  static String keyFor(String reciterId, int surahNumber, int ayahNumber) {
    return '$reciterId:$surahNumber:$ayahNumber';
  }

  static String _relativePath(
    String reciterId,
    int surahNumber,
    int ayahNumber,
  ) {
    final surah = surahNumber.toString().padLeft(3, '0');
    final ayah = ayahNumber.toString().padLeft(3, '0');
    return '$reciterId/$surah/$ayah.mp3';
  }

  Future<Map<String, String>> load() => _store.scan();

  /// Downloads one ayah and returns its local file path. The caller checks
  /// [load] first so already-present files are not downloaded again.
  Future<String> downloadItem({
    required Reciter reciter,
    required AudioDownloadItem item,
  }) {
    return _store.download(
      url: item.url,
      relativePath: _relativePath(
        reciter.id,
        item.surahNumber,
        item.ayahNumber,
      ),
    );
  }

  Future<void> deleteSurah({
    required Reciter reciter,
    required int surahNumber,
  }) {
    return _store.deleteDirectory(
      '${reciter.id}/${surahNumber.toString().padLeft(3, '0')}',
    );
  }

  Future<void> deleteReciter(Reciter reciter) {
    return _store.deleteDirectory(reciter.id);
  }
}
