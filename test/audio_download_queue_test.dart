import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_quran/data/repositories/audio_download_repository.dart';
import 'package:my_quran/domain/entities/reciter.dart';
import 'package:my_quran/domain/entities/reading_progress.dart';
import 'package:my_quran/domain/entities/juz.dart';
import 'package:my_quran/presentation/providers/audio_download_provider.dart';
import 'package:my_quran/presentation/providers/audio_provider.dart';
import 'package:my_quran/presentation/providers/core_providers.dart';

class _FakeAudioDownloadRepository extends AudioDownloadRepository {
  _FakeAudioDownloadRepository();

  final Map<String, String> stored = {};
  final List<int> started = [];
  Completer<void>? gate;
  int? gatedAyah;

  @override
  Future<Map<String, String>> load() async => Map.of(stored);

  @override
  Future<String> downloadItem({
    required Reciter reciter,
    required AudioDownloadItem item,
  }) async {
    started.add(item.ayahNumber);
    if (item.ayahNumber == gatedAyah) await gate?.future;
    final key = AudioDownloadRepository.keyFor(
      reciter.id,
      item.surahNumber,
      item.ayahNumber,
    );
    final path =
        '/tmp/${reciter.id}/${item.surahNumber}/${item.ayahNumber}.mp3';
    stored[key] = path;
    return path;
  }

  @override
  Future<void> deleteReciter(Reciter reciter) async {
    stored.removeWhere((key, _) => key.startsWith('${reciter.id}:'));
  }
}

List<AudioDownloadItem> _items([int count = 3]) {
  return [
    for (var ayah = 1; ayah <= count; ayah++)
      AudioDownloadItem(
        url: 'https://example.test/001${ayah.toString().padLeft(3, '0')}.mp3',
        surahNumber: 1,
        ayahNumber: ayah,
      ),
  ];
}

void main() {
  group('juz division', () {
    test('covers all 30 juz exactly once', () {
      expect(juzStarts, hasLength(30));
      expect(juzVerseRefs, hasLength(30));
      expect(
        juzVerseRefs.fold<int>(0, (total, verses) => total + verses.length),
        totalQuranVerses,
      );
      expect(juzVerseRefs.first.first, (surah: 1, ayah: 1));
      expect(juzVerseRefs.last.last, (surah: 114, ayah: 6));
    });

    test('each juz starts at its declared verse', () {
      for (var index = 0; index < juzStarts.length; index++) {
        expect(juzVerseRefs[index].first, juzStarts[index]);
        expect(juzVerseCount(index + 1), greaterThan(0));
      }
    });
  });

  group('bulk audio download', () {
    late _FakeAudioDownloadRepository repository;
    late ProviderContainer container;

    setUp(() {
      repository = _FakeAudioDownloadRepository();
      container = ProviderContainer(
        overrides: [
          audioDownloadRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
    });

    test('downloads all queued files and exposes local paths', () async {
      await container.read(audioDownloadsProvider.future);
      final notifier = container.read(audioDownloadsProvider.notifier);

      await notifier.startDownload(
        reciter: Reciter.misharyAlafasy,
        title: 'Surat Al-Fatihah',
        scope: AudioDownloadScope.surah,
        items: _items(),
      );

      final state = container.read(audioDownloadsProvider).value!;
      expect(state.job!.isFinished, isTrue);
      expect(state.job!.completedFiles, 3);
      expect(state.job!.percent, 100);
      expect(state.paths, hasLength(3));
      expect(
        state.pathFor(Reciter.misharyAlafasy.id, 1, 2),
        contains('/1/2.mp3'),
      );
    });

    test('pausing keeps the job ready to resume', () async {
      await container.read(audioDownloadsProvider.future);
      final notifier = container.read(audioDownloadsProvider.notifier);
      repository.gate = Completer<void>();
      repository.gatedAyah = 2;

      final run = notifier.startDownload(
        reciter: Reciter.misharyAlafasy,
        title: 'Surat Al-Fatihah',
        scope: AudioDownloadScope.surah,
        items: _items(),
      );
      while (!repository.started.contains(2)) {
        await Future<void>.delayed(Duration.zero);
      }

      notifier.pause();
      expect(
        container.read(audioDownloadsProvider).value!.job!.isPaused,
        isTrue,
      );

      repository.gate!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(audioDownloadsProvider).value!.job!.isPaused,
        isTrue,
      );

      await notifier.resume();
      await run;
      final state = container.read(audioDownloadsProvider).value!;
      expect(state.job!.isFinished, isTrue);
      expect(state.paths, hasLength(3));
    });

    test('cancelling stops the queue without losing finished files', () async {
      await container.read(audioDownloadsProvider.future);
      final notifier = container.read(audioDownloadsProvider.notifier);
      repository.gate = Completer<void>();
      repository.gatedAyah = 2;

      final run = notifier.startDownload(
        reciter: Reciter.misharyAlafasy,
        title: 'Surat Al-Fatihah',
        scope: AudioDownloadScope.surah,
        items: _items(),
      );
      while (!repository.started.contains(2)) {
        await Future<void>.delayed(Duration.zero);
      }

      notifier.cancel();
      repository.gate!.complete();
      await run;

      final state = container.read(audioDownloadsProvider).value!;
      expect(state.job!.isCancelled, isTrue);
      expect(state.job!.isActive, isFalse);
      expect(state.paths.length, greaterThanOrEqualTo(1));
      expect(state.paths.length, lessThan(3));
    });

    test('deleting a qori removes only that qori paths', () async {
      await container.read(audioDownloadsProvider.future);
      final notifier = container.read(audioDownloadsProvider.notifier);
      await notifier.startDownload(
        reciter: Reciter.misharyAlafasy,
        title: 'Surat Al-Fatihah',
        scope: AudioDownloadScope.surah,
        items: _items(2),
      );

      await notifier.deleteReciter(Reciter.misharyAlafasy);

      final state = container.read(audioDownloadsProvider).value!;
      expect(state.paths, isEmpty);
      expect(repository.stored, isEmpty);
      expect(state.job, isNull);
    });
  });

  test('AudioTrack prefers a downloaded file over the network', () {
    const track = AudioTrack(
      url: 'https://example.test/001001.mp3',
      localPath: '/tmp/quran_audio/05/001/001.mp3',
      surahNumber: 1,
      ayahNumber: 1,
      surahName: 'Al-Fatihah',
    );

    expect(track.uri.scheme, 'file');
    expect(track.uri.path, '/tmp/quran_audio/05/001/001.mp3');
  });
}
