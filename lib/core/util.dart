import 'dart:math';

final Random rng = Random();

/// معرّف ثابت وفريد للعناصر والوسائط والجلسات.
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${rng.nextInt(0x7fffffff).toRadixString(36)}';

List<T> shuffled<T>(Iterable<T> items) {
  final l = items.toList();
  l.shuffle(rng);
  return l;
}

/// عدد الأعمدة المناسب لعرض معيّن (بدل رقم ثابت).
int columnsFor(double width, double minTile, {int maxCols = 10}) {
  final c = (width / minTile).floor();
  if (c < 1) return 1;
  if (c > maxCols) return maxCols;
  return c;
}

String fmtMs(int ms) {
  final total = (ms / 1000).ceil();
  final m = total ~/ 60;
  final s = total % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// الفائز من نقاط فريقين: 0 أو 1، و null عند التعادل.
int? winnerOf(List<int> scores) {
  if (scores[0] == scores[1]) return null;
  return scores[0] > scores[1] ? 0 : 1;
}
