import 'package:hive/hive.dart';

import '../../domain/repositories/mushaf_download_repository.dart';

/// Stores the offline mushaf index next to the cached Quran text. Keeping it
/// in Hive means a finished download survives app restarts without any network
/// or in-memory state.
class MushafDownloadRepositoryImpl implements MushafDownloadRepository {
  MushafDownloadRepositoryImpl(this._box);

  final Box<dynamic> _box;

  static const String _downloadedKey = 'mushaf_downloaded_surahs';

  @override
  Set<int> downloadedSurahs() {
    final raw = _box.get(_downloadedKey);
    if (raw is! List) return {};
    return {
      for (final value in raw)
        if (value is num) value.toInt(),
    };
  }

  @override
  bool isDownloaded(int surahNumber) {
    return downloadedSurahs().contains(surahNumber);
  }

  @override
  Future<void> markDownloaded(int surahNumber) async {
    final next = {...downloadedSurahs(), surahNumber}.toList()..sort();
    await _box.put(_downloadedKey, next);
  }

  @override
  Future<void> clear() => _box.delete(_downloadedKey);
}
