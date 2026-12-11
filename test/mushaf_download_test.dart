import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:my_quran/data/repositories/mushaf_download_repository_impl.dart';
import 'package:my_quran/domain/entities/ayah.dart';
import 'package:my_quran/domain/entities/surah.dart';
import 'package:my_quran/domain/repositories/mushaf_download_repository.dart';
import 'package:my_quran/domain/repositories/quran_repository.dart';
import 'package:my_quran/presentation/providers/core_providers.dart';
import 'package:my_quran/presentation/providers/mushaf_download_provider.dart';

const _surah = Surah(
  number: 1,
  name: 'الفاتحة',
  latinName: 'Al-Fatihah',
  meaning: 'Pembukaan',
  verseCount: 7,
  revelation: 'Mekah',
  description: '',
);

SurahDetail _detail(int surahNumber) {
  return SurahDetail(
    surah: Surah(
      number: surahNumber,
      name: _surah.name,
      latinName: _surah.latinName,
      meaning: _surah.meaning,
      verseCount: 1,
      revelation: _surah.revelation,
      description: _surah.description,
    ),
    ayahs: [
      Ayah(
        surahNumber: surahNumber,
        number: 1,
        arabic: 'بِسْمِ اللّٰهِ',
        translation: 'Dengan nama Allah',
      ),
    ],
  );
}

class _FakeQuranRepository implements QuranRepository {
  final List<int> requested = [];
  Completer<void>? gate;
  bool deletedOfflineMushaf = false;
  Future<void> Function()? onDelete;

  @override
  Future<List<Surah>> getSurahs({bool forceRefresh = false}) async => [_surah];

  @override
  Future<SurahDetail> getSurahDetail(
    int surahNumber, {
    bool forceRefresh = false,
  }) async {
    requested.add(surahNumber);
    if (surahNumber == 2) await gate?.future;
    return _detail(surahNumber);
  }

  @override
  Future<void> deleteOfflineMushaf() async {
    deletedOfflineMushaf = true;
    await onDelete?.call();
  }
}

class _MemoryDownloadRepository implements MushafDownloadRepository {
  final Set<int> stored = {};

  @override
  Set<int> downloadedSurahs() => Set.of(stored);

  @override
  bool isDownloaded(int surahNumber) => stored.contains(surahNumber);

  @override
  Future<void> markDownloaded(int surahNumber) async {
    stored.add(surahNumber);
  }

  @override
  Future<void> clear() async {
    stored.clear();
  }
}

void main() {
  group('MushafDownloadRepositoryImpl', () {
    late Directory tempDir;
    late Box<dynamic> box;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'my_quran_mushaf_download_test',
      );
      Hive.init(tempDir.path);
      box = await Hive.openBox<dynamic>('mushaf_download_test');
    });

    setUp(() async {
      await box.clear();
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('persists downloaded surahs across repository instances', () async {
      final repository = MushafDownloadRepositoryImpl(box);
      expect(repository.downloadedSurahs(), isEmpty);

      await repository.markDownloaded(2);
      await repository.markDownloaded(1);
      await repository.markDownloaded(2);

      final reloaded = MushafDownloadRepositoryImpl(box);
      expect(reloaded.downloadedSurahs(), {1, 2});
      expect(reloaded.isDownloaded(2), isTrue);
      expect(reloaded.isDownloaded(3), isFalse);
    });
  });

  group('MushafDownloadNotifier', () {
    late _FakeQuranRepository quran;
    late _MemoryDownloadRepository downloads;
    late ProviderContainer container;

    setUp(() {
      quran = _FakeQuranRepository();
      downloads = _MemoryDownloadRepository();
      quran.onDelete = downloads.clear;
      container = ProviderContainer(
        overrides: [
          quranRepositoryProvider.overrideWithValue(quran),
          mushafDownloadRepositoryProvider.overrideWithValue(downloads),
        ],
      );
      addTearDown(container.dispose);
    });

    test('downloads every surah and reports completion', () async {
      await container.read(mushafDownloadProvider.future);
      final notifier = container.read(mushafDownloadProvider.notifier);

      await notifier.startOrResume();

      final state = container.read(mushafDownloadProvider).value!;
      expect(state.downloadedCount, MushafDownloadState.totalSurahs);
      expect(state.isComplete, isTrue);
      expect(state.percent, 100);
      expect(state.isDownloading, isFalse);
      expect(downloads.stored, hasLength(MushafDownloadState.totalSurahs));
    });

    test('deleting clears markers and cached offline text', () async {
      await container.read(mushafDownloadProvider.future);
      final notifier = container.read(mushafDownloadProvider.notifier);
      await notifier.startOrResume();

      await notifier.deleteDownload();

      final state = container.read(mushafDownloadProvider).value!;
      expect(state.downloaded, isEmpty);
      expect(state.isComplete, isFalse);
      expect(quran.deletedOfflineMushaf, isTrue);
      expect(downloads.stored, isEmpty);
    });

    test(
      'cancelling keeps finished surahs and resuming fills the rest',
      () async {
        await container.read(mushafDownloadProvider.future);
        final notifier = container.read(mushafDownloadProvider.notifier);
        quran.gate = Completer<void>();

        final run = notifier.startOrResume();
        while (!quran.requested.contains(2)) {
          await Future<void>.delayed(Duration.zero);
        }

        notifier.cancel();
        expect(
          container.read(mushafDownloadProvider).value?.isCancelling,
          isTrue,
        );

        quran.gate!.complete();
        await run;

        final paused = container.read(mushafDownloadProvider).value!;
        expect(paused.downloaded, containsAll([1, 2]));
        expect(paused.isDownloading, isFalse);
        expect(paused.isCancelling, isFalse);
        expect(paused.error, isNull);
        expect(paused.isComplete, isFalse);

        await notifier.startOrResume();

        final resumed = container.read(mushafDownloadProvider).value!;
        expect(resumed.isComplete, isTrue);
        expect(resumed.downloaded, containsAll([1, 2, 3, 114]));
        expect(downloads.stored, hasLength(MushafDownloadState.totalSurahs));
      },
    );
  });
}
