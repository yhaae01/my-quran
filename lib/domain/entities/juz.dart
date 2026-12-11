import 'reading_progress.dart';

/// First verse of every juz in the standard 30-juz division (1-based).
const List<({int surah, int ayah})> juzStarts = [
  (surah: 1, ayah: 1),
  (surah: 2, ayah: 142),
  (surah: 2, ayah: 253),
  (surah: 3, ayah: 93),
  (surah: 4, ayah: 24),
  (surah: 4, ayah: 148),
  (surah: 5, ayah: 82),
  (surah: 6, ayah: 111),
  (surah: 7, ayah: 88),
  (surah: 8, ayah: 41),
  (surah: 9, ayah: 93),
  (surah: 11, ayah: 6),
  (surah: 12, ayah: 53),
  (surah: 15, ayah: 1),
  (surah: 17, ayah: 1),
  (surah: 18, ayah: 75),
  (surah: 21, ayah: 1),
  (surah: 23, ayah: 1),
  (surah: 25, ayah: 21),
  (surah: 27, ayah: 56),
  (surah: 29, ayah: 46),
  (surah: 33, ayah: 31),
  (surah: 36, ayah: 28),
  (surah: 39, ayah: 32),
  (surah: 41, ayah: 47),
  (surah: 46, ayah: 1),
  (surah: 51, ayah: 31),
  (surah: 58, ayah: 1),
  (surah: 67, ayah: 1),
  (surah: 78, ayah: 1),
];

/// Every verse in each juz, in canonical reading order.
final List<List<({int surah, int ayah})>> juzVerseRefs = _buildJuzVerseRefs();

int juzVerseCount(int juz) => juzVerseRefs[juz.clamp(1, 30) - 1].length;

List<List<({int surah, int ayah})>> _buildJuzVerseRefs() {
  final result = List.generate(30, (_) => <({int surah, int ayah})>[]);
  final boundaries = [
    for (final start in juzStarts)
      cumulativeVerseNumber(start.surah, start.ayah),
  ];

  var juzIndex = 0;
  var verse = 0;
  for (var surah = 1; surah <= surahVerseCounts.length; surah++) {
    for (var ayah = 1; ayah <= surahVerseCounts[surah - 1]; ayah++) {
      verse++;
      while (juzIndex < 29 && verse >= boundaries[juzIndex + 1]) {
        juzIndex++;
      }
      result[juzIndex].add((surah: surah, ayah: ayah));
    }
  }
  return result;
}
