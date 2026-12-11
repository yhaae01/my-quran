import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_quran/domain/entities/ayah.dart';
import 'package:my_quran/domain/entities/bookmark.dart';
import 'package:my_quran/domain/entities/mushaf.dart';
import 'package:my_quran/domain/entities/reading_progress.dart';
import 'package:my_quran/domain/entities/surah.dart';
import 'package:my_quran/domain/repositories/bookmark_repository.dart';
import 'package:my_quran/domain/repositories/reading_progress_repository.dart';
import 'package:my_quran/presentation/providers/core_providers.dart';
import 'package:my_quran/presentation/widgets/mushaf_page_widget.dart';

class _FakeBookmarkRepository implements BookmarkRepository {
  final List<Bookmark> saved = [];

  @override
  Future<List<Bookmark>> getBookmarks() async => List.of(saved);

  @override
  Future<void> saveBookmark(Bookmark bookmark) async {
    saved.add(bookmark);
  }

  @override
  Future<void> deleteBookmark(String id) async {
    saved.removeWhere((bookmark) => bookmark.id == id);
  }
}

class _FakeReadingProgressRepository implements ReadingProgressRepository {
  @override
  ReadingProgress? load() => null;

  @override
  Future<void> save(ReadingProgress progress) async {}
}

const _surah = Surah(
  number: 1,
  name: 'الفاتحة',
  latinName: 'Al-Fatihah',
  meaning: 'Pembukaan',
  verseCount: 7,
  revelation: 'Mekah',
  description: '',
);

const _page = MushafPage(
  number: 1,
  juz: 1,
  style: MushafStyle.kemenag,
  surahs: [_surah],
  ayahs: [
    Ayah(
      surahNumber: 1,
      number: 1,
      arabic: 'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
      uthmani: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ',
      translation: 'Dengan nama Allah Yang Maha Pengasih lagi Maha Penyayang.',
    ),
  ],
);

Widget _wrap(
  _FakeBookmarkRepository repository, {
  AyahSelection? selectedAyah,
  void Function(Surah surah, Ayah ayah)? onAyahTap,
  VoidCallback? onDismissSelection,
}) {
  return ProviderScope(
    overrides: [
      bookmarkRepositoryProvider.overrideWithValue(repository),
      readingProgressRepositoryProvider.overrideWithValue(
        _FakeReadingProgressRepository(),
      ),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: MushafPageWidget(
          page: _page,
          selectedAyah: selectedAyah,
          onAyahTap: onAyahTap,
          onDismissSelection: onDismissSelection,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('mushaf page shows the surah, ayah and page number', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_FakeBookmarkRepository()));

    expect(find.text('Hal. 1'), findsOneWidget);
    expect(find.text('Juz 1'), findsOneWidget);
    expect(find.textContaining('الفاتحة'), findsWidgets);
    expect(find.textContaining('بِسْمِ اللّٰهِ'), findsOneWidget);
  });

  testWidgets('tapping an ayah reports it for selection', (tester) async {
    Surah? tappedSurah;
    Ayah? tappedAyah;
    await tester.pumpWidget(
      _wrap(
        _FakeBookmarkRepository(),
        onAyahTap: (surah, ayah) {
          tappedSurah = surah;
          tappedAyah = ayah;
        },
      ),
    );

    // Arabic text flows right-to-left, so tap near the top-right glyph run
    // rather than the geometric centre of the full-width paragraph.
    final ayahText = find.textContaining('بِسْمِ اللّٰهِ');
    await tester.tapAt(tester.getTopRight(ayahText) + const Offset(-30, 24));
    await tester.pumpAndSettle();

    expect(tappedSurah?.number, 1);
    expect(tappedAyah?.number, 1);
  });

  testWidgets('tapping an ayah does not also dismiss the selection', (
    tester,
  ) async {
    var tapped = false;
    var dismissed = false;
    await tester.pumpWidget(
      _wrap(
        _FakeBookmarkRepository(),
        onAyahTap: (_, _) => tapped = true,
        onDismissSelection: () => dismissed = true,
      ),
    );

    final ayahText = find.textContaining('بِسْمِ اللّٰهِ');
    await tester.tapAt(tester.getTopRight(ayahText) + const Offset(-30, 24));
    await tester.pumpAndSettle();

    expect(tapped, isTrue);
    expect(dismissed, isFalse);
  });

  testWidgets('the selected ayah is tinted across its text span', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        _FakeBookmarkRepository(),
        selectedAyah: (surahNumber: 1, verseNumber: 1),
      ),
    );

    final richText = tester.widget<RichText>(
      find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('بِسْمِ اللّٰهِ'),
      ),
    );
    TextSpan? ayahSpan;
    richText.text.visitChildren((span) {
      if (span is TextSpan &&
          (span.text?.contains('بِسْمِ اللّٰهِ') ?? false)) {
        ayahSpan = span;
        return false;
      }
      return true;
    });

    expect(ayahSpan?.style?.backgroundColor, isNotNull);
  });

  testWidgets('tapping outside an ayah dismisses the selection', (
    tester,
  ) async {
    var dismissed = false;
    await tester.pumpWidget(
      _wrap(
        _FakeBookmarkRepository(),
        selectedAyah: (surahNumber: 1, verseNumber: 1),
        onDismissSelection: () => dismissed = true,
      ),
    );

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });
}
