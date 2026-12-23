/// منطق نقاط خالص (بدون واجهة) عشان يتختبر بسهولة.

// ───────── حارة المثقفين ─────────

const Map<String, int> kHaaraBase = {'100': 100, '200': 200, '300': 300};
const Map<String, int> kHaaraSeconds = {'100': 60, '200': 50, '300': 45};

/// نقاط السؤال حسب لونه.
int haaraPoints(String color) => kHaaraBase[color]!;

/// يرجع التغيير في نقاط الفريقين [فريق0, فريق1] نتيجة سؤال.
/// mode: normal (الفريق صاحب الدور يجاوب) | mine (ارمي لغم: الخصم يجاوب)
///       | steal (اخطف بسرعة: الخصم يجاوب).
/// mutab: المطب مفعّل من الفريق صاحب الدور.
List<int> haaraDelta({
  required String color,
  required int team,
  required String mode,
  required bool mutab,
  required bool correct,
}) {
  final d = [0, 0];
  final opp = 1 - team;
  final pts = haaraPoints(color);
  final base = pts;
  if (mode == 'normal') {
    if (correct) {
      d[team] += pts;
      if (mutab) d[opp] -= base;
    }
  } else if (mode == 'mine') {
    d[opp] += correct ? pts : -pts;
  } else if (mode == 'steal') {
    if (correct) d[opp] += pts;
  }
  return d;
}

// ───────── اللهو الخفي ─────────

/// نقاط الإجابة بحسب عدد التلميحات الظاهرة وقت الإجابة.
int hiddenPoints(int hintsShown) {
  if (hintsShown <= 1) return 3;
  if (hintsShown <= 3) return 2;
  return 1;
}

// ───────── الأسانسير ─────────

/// نقاط الإجابة رقم n (1..13).
int elevatorAnswerPoints(int n) {
  if (n <= 10) return n;
  return -(n - 10); // 11 → -1 ، 12 → -2 ، 13 → -3
}

/// assign[i] = 0 أو 1 (الفريق اللي أخد الإجابة i+1) أو -1 (لم تُستخدم).
/// مكافأة: لو فريق أخد 11 و12 و13 كلهم: تُلغى الخصومات الستة وتُضاف ستة نقاط.
int elevatorTeamScore(List<int> assign, int team) {
  var s = 0;
  for (var i = 0; i < assign.length; i++) {
    if (assign[i] == team) s += elevatorAnswerPoints(i + 1);
  }
  if (assign.length >= 13 &&
      assign[10] == team &&
      assign[11] == team &&
      assign[12] == team) {
    s += 12; // +6 استرجاع، +6 إضافية
  }
  return s;
}

// ───────── قنبلة موقوتة ─────────

/// kind: correct | wrong | opp. الفريق صاحب الدور = team.
List<int> bombDelta(String kind, int team) {
  final d = [0, 0];
  if (kind == 'correct') d[team] = 1;
  if (kind == 'opp') d[1 - team] = 1;
  return d;
}
