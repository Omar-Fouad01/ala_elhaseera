import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';

import '../core/sound.dart';
import '../core/tokens.dart';
import '../core/util.dart';
import '../data/bank_repo.dart';
import '../data/models.dart';
import '../data/section_repo.dart';
import '../session/scoring.dart';
import '../session/session_service.dart';
import '../ui/category_icons.dart';
import '../ui/sections_screen.dart';
import '../ui/timer.dart';
import '../ui/widgets.dart';
import 'game_base.dart';

const Map<String, String> kAidNames = {
  'mutab': 'المطب',
  'emergency': 'كلم الطوارئ',
  'second': 'فرصة تانية',
  'steal': 'اخطف بسرعة',
  'hint': 'هينت',
  'shoulder': 'كتف قانوني',
  'pause': 'وقفة يا مدحت',
  'mine': 'ارمي لغم',
};
const List<String> kAidOrder = [
  'mutab',
  'emergency',
  'second',
  'steal',
  'hint',
  'shoulder',
  'pause',
  'mine'
];
const List<String> kOwnAids = ['second', 'hint', 'pause', 'emergency', 'mine'];
const List<String> kOppAids = ['shoulder', 'steal'];
/// مستويات النقاط (مفاتيح البنك).
const List<String> kColors = ['100', '200', '300'];

class HQ {
  final BankItem item;
  final int team;
  final String cat;
  final String color;
  bool done;
  HQ(this.item, this.team, this.cat, this.color, {this.done = false});

  Map<String, dynamic> toJson() =>
      {'item': item.toJson(), 'team': team, 'cat': cat, 'color': color, 'done': done};

  factory HQ.fromJson(Map<String, dynamic> j) => HQ(
        BankItem.fromJson(Map<String, dynamic>.from(j['item'] as Map)),
        j['team'] as int,
        j['cat'] as String,
        legacyHaaraLevel(j['color'] as String)!,
        done: j['done'] == true,
      );
}

class HaaraController extends GameController {
  HaaraController(SessionService s, int i) : super(s, i) {
    timer = TimerController(60000, onPersist: _persist);
    callTimer = TimerController(30000, onPersist: _persist);
  }

  late final TimerController timer;
  late final TimerController callTimer;

  /// cats | aids | board | question
  String phase = 'cats';

  /// الفقرات الستة المختارة (الاختيار مفتوح بدون تحديد مين اختارها).
  List<String> chosen = [];
  List<Set<String>> aidSel = [<String>{}, <String>{}];
  List<Set<String>> aidUsed = [<String>{}, <String>{}];
  List<HQ> qs = [];
  int turn = 0;
  int cur = -1;
  List<int> pts = [0, 0];

  // حالة السؤال الحالي
  bool mutab = false;
  String mode = 'normal';
  /// اخطف بسرعة: 0 = الفريق الأصلي بيجاوب الأول، 1 = الخصم بيجاوب بعد غلطهم.
  int stealStage = 0;
  List<String> qAids = [];
  List<String> oppAids = [];
  bool answerShown = false;
  bool resolved = false;
  bool callVisible = false;
  List<int> lastDelta = [0, 0];

  @override
  List<int> get scores => pts;

  void _persist() => session.saveGameState(index, encode(), scores);

  static Future<HaaraController> load(SessionService s, int idx) async {
    final c = HaaraController(s, idx);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) c.restore(saved);
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'phase': phase,
        'chosen': chosen,
        'aidSel': aidSel.map((e) => e.toList()).toList(),
        'aidUsed': aidUsed.map((e) => e.toList()).toList(),
        'qs': qs.map((q) => q.toJson()).toList(),
        'turn': turn,
        'cur': cur,
        'pts': pts,
        'mutab': mutab,
        'mode': mode,
        'stealStage': stealStage,
        'qAids': qAids,
        'oppAids': oppAids,
        'ans': answerShown,
        'resolved': resolved,
        'callVisible': callVisible,
        'lastDelta': lastDelta,
        'timer': timer.toJson(),
        'call': callTimer.toJson(),
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    phase = j['phase'] as String;
    if (phase == 'mark') phase = 'board'; // جلسات قديمة كان فيها دبل/نص
    if (j['chosen'] != null) {
      chosen = (j['chosen'] as List).map((e) => e.toString()).toList();
    } else {
      // جلسات قديمة: فريقين + مقدّم
      chosen = [
        for (final l in (j['teamCats'] as List? ?? const []))
          for (final e in l as List) e.toString(),
        if (j['hostCat'] != null) j['hostCat'] as String,
      ];
    }
    aidSel = (j['aidSel'] as List).map((l) => (l as List).map((e) => e.toString()).toSet()).toList();
    aidUsed =
        (j['aidUsed'] as List).map((l) => (l as List).map((e) => e.toString()).toSet()).toList();
    qs = (j['qs'] as List).map((e) => HQ.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    turn = j['turn'] as int;
    cur = j['cur'] as int;
    pts = (j['pts'] as List).map((e) => e as int).toList();
    mutab = j['mutab'] == true;
    mode = j['mode'] as String;
    stealStage = (j['stealStage'] as int?) ?? 0;
    qAids = (j['qAids'] as List).map((e) => e.toString()).toList();
    oppAids = (j['oppAids'] as List).map((e) => e.toString()).toList();
    answerShown = j['ans'] == true;
    resolved = j['resolved'] == true;
    callVisible = j['callVisible'] == true;
    lastDelta = (j['lastDelta'] as List).map((e) => e as int).toList();
    timer.restore(Map<String, dynamic>.from(j['timer'] as Map));
    callTimer.restore(Map<String, dynamic>.from(j['call'] as Map));
    finished = j['finished'] == true;
  }

  // ───────── اختيار التصنيفات والسحب ─────────

  static const int kCatCount = 6;

  List<String> get allChosen => chosen;
  bool get catsReady => chosen.length == kCatCount;

  void toggleCat(String cat) {
    if (chosen.contains(cat)) {
      chosen.remove(cat);
    } else if (chosen.length < kCatCount) {
      chosen.add(cat);
    }
    commit();
  }

  /// سحب 2 سؤال من كل لون في كل تصنيف، وتوزيع واحد لكل فريق.
  Future<void> drawQuestions() async {
    final out = <HQ>[];
    for (final cat in allChosen) {
      for (final col in kColors) {
        final items = await BankRepo.items('haara', category: cat, level: col);
        if (items.length < 2) {
          throw InsufficientContent('الفقرة "$cat" محتاجة سؤالين على الأقل في مستوى $col نقطة.');
        }
        final two = shuffled(items).take(2).toList();
        out.add(HQ(two[0], 0, cat, col));
        out.add(HQ(two[1], 1, cat, col));
      }
    }
    qs = out;
    phase = 'aids';
    notifyListeners();
    await registerDraw('haara', out.map((q) => q.item.id).toList());
  }

  // ───────── المساعدات ─────────

  void toggleAidSel(int team, String key) {
    final s = aidSel[team];
    if (s.contains(key)) {
      s.remove(key);
    } else if (s.length < 3) {
      s.add(key);
    }
    commit();
  }

  bool get aidsReady => aidSel[0].length == 3 && aidSel[1].length == 3;

  void confirmAids() {
    phase = 'board';
    turn = startTeam < 0 ? 0 : startTeam;
    commit();
  }

  // ───────── اللعب ─────────

  bool get allDone => qs.isNotEmpty && qs.every((q) => q.done);

  void openQuestion(int i) {
    cur = i;
    phase = 'question';
    mode = 'normal';
    stealStage = 0;
    qAids = [];
    oppAids = [];
    answerShown = false;
    resolved = false;
    callVisible = false;
    lastDelta = [0, 0];
    timer.configure(kHaaraSeconds[qs[i].color]! * 1000);
    callTimer.configure(30000);
    commit();
  }

  void toggleAnswer() {
    answerShown = !answerShown; // لا يؤثر على المؤقت
    commit();
  }

  bool aidAvailable(int team, String key) =>
      aidSel[team].contains(key) && !aidUsed[team].contains(key);

  void toggleMutab() {
    if (phase != 'board' || allDone) return;
    if (!mutab && !aidAvailable(turn, 'mutab')) return;
    mutab = !mutab;
    commit();
  }

  /// استخدام مساعدة داخل السؤال (مرة واحدة لكل فريق في اللعبة).
  void useAid(String key) {
    if (resolved) return;
    if (kOwnAids.contains(key)) {
      if (!aidAvailable(turn, key)) return;
      aidUsed[turn].add(key);
      qAids.add(key);
      switch (key) {
        case 'pause':
          timer.addTime(timer.originalMs); // مضاعفة وقت السؤال
          break;
        case 'emergency':
          callVisible = true;
          break;
        case 'mine':
          mode = 'mine';
          break;
        default:
          break;
      }
    } else if (kOppAids.contains(key)) {
      final opp = 1 - turn;
      if (!aidAvailable(opp, key)) return;
      if (key == 'steal' && !canSteal) return;
      aidUsed[opp].add(key);
      oppAids.add(key);
      if (key == 'steal') mode = 'steal';
    }
    commit();
  }

  /// اخطف بسرعة: بعد 10 ثواني من بدء السؤال، لو الفريق الأصلي ما استخدمش أي مساعدة في السؤال.
  bool get canSteal =>
      !resolved &&
      mode == 'normal' &&
      qAids.isEmpty &&
      timer.started &&
      timer.elapsedMs >= 10000 &&
      aidAvailable(1 - turn, 'steal');

  void resolve(bool correct) {
    if (resolved || cur < 0) return;
    final q = qs[cur];
    var m = mode;
    if (mode == 'steal' && stealStage == 0) {
      if (!correct) {
        // الفريق الأصلي غلط: الفرصة تروح للخصم (يبدأ وقت جديد).
        stealStage = 1;
        timer.reset();
        Sound.play('wrong');
        commit();
        return;
      }
      // الفريق الأصلي جاوب صح: اخطف بسرعة ضاعت على الخصم.
      m = 'normal';
    }
    final d = haaraDelta(
      color: q.color,
      team: turn,
      mode: m,
      mutab: mutab,
      correct: correct,
    );
    pts[0] += d[0];
    pts[1] += d[1];
    lastDelta = d;
    if (mutab) aidUsed[turn].add('mutab');
    q.done = true;
    resolved = true;
    timer.pause();
    callTimer.pause();
    Sound.play(correct ? 'correct' : 'wrong');
    commit();
  }

  void backToBoard() {
    if (!resolved) return;
    cur = -1;
    mutab = false;
    turn = 1 - turn;
    phase = 'board';
    commit();
  }

  void adjust(int team, int delta) {
    pts[team] += delta;
    commit();
  }

  @override
  void dispose() {
    timer.dispose();
    callTimer.dispose();
    super.dispose();
  }
}

// ═════════════════════════ الواجهة ═════════════════════════

class HaaraGame extends StatelessWidget {
  final SessionService session;
  final int index;
  const HaaraGame({super.key, required this.session, required this.index});

  @override
  Widget build(BuildContext context) {
    return GameLoader<HaaraController>(
      create: () => HaaraController.load(session, index),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          switch (c.phase) {
            case 'cats':
              return _CatsStep(c: c);
            case 'aids':
              return _AidsStep(c: c);
            case 'question':
              return _QuestionStep(c: c);
            default:
              return _BoardStep(c: c);
          }
        },
      ),
    );
  }
}

const Map<String, IconData> kAidIcons = {
  'mutab': Icons.warning_amber_rounded,
  'emergency': Icons.phone_in_talk,
  'second': Icons.looks_two,
  'steal': Icons.flash_on,
  'hint': Icons.lightbulb,
  'shoulder': Icons.gavel,
  'pause': Icons.pause_circle,
  'mine': Icons.local_fire_department,
};

/// دايرة وسيلة مساعدة بلونها وأيقونتها.
/// used: مستخدمة (رمادي + ✓). onTap != null أو on: ممتلئة. غير كده: لونها خفيف.
class _AidDot extends StatelessWidget {
  final String k;
  final bool used;
  final bool on;
  final VoidCallback? onTap;
  final double size;
  final bool showLabel;
  const _AidDot({
    required this.k,
    this.used = false,
    this.on = false,
    this.onTap,
    this.size = 34,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final col = aidColor(k);
    final solid = !used && (onTap != null || on);
    final bg = used ? tint(t.text, 0.12) : (solid ? col : tint(col, 0.16));
    final fg = used ? t.muted : (solid ? Tk.onColor(col) : col);
    Widget dot = Material(
      color: bg,
      shape: CircleBorder(
          side: BorderSide(color: used ? t.muted : (on ? t.gold : col), width: on ? 3 : 2)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(used ? Icons.check : kAidIcons[k], size: size * 0.55, color: fg),
        ),
      ),
    );
    dot = Tooltip(message: kAidNames[k]!, child: dot);
    if (!showLabel) return dot;
    return SizedBox(
      width: size + 26,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        dot,
        Text(kAidNames[k]!,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 9.5,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: used ? t.muted : t.text,
                decoration: used ? TextDecoration.lineThrough : null)),
      ]),
    );
  }
}

// ───────────── اختيار الفقرات (6، مفتوح) ─────────────

class _CatsStep extends StatefulWidget {
  final HaaraController c;
  const _CatsStep({required this.c});
  @override
  State<_CatsStep> createState() => _CatsStepState();
}

class _CatsData {
  final Map<String, Map<String, int>> counts;
  final Map<String, Section> sections;
  final Map<String, String?> groupIcons;
  _CatsData(this.counts, this.sections, this.groupIcons);
}

class _CatsStepState extends State<_CatsStep> {
  late Future<_CatsData> _f;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<_CatsData> _load() async => _CatsData(
        await BankRepo.haaraCounts(),
        await SectionRepo.all(),
        {for (final g in await GroupRepo.all()) g.name: g.icon},
      );

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final t = context.tk;
    return FutureBuilder<_CatsData>(
      future: _f,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final data = snap.data!;
        final valid = data.counts.entries
            .where((e) => kColors.every((k) => (e.value[k] ?? 0) >= 2))
            .map((e) => e.key)
            .toList()
          ..sort();
        final groups = <String, List<String>>{};
        for (final n in valid) {
          groups.putIfAbsent(data.sections[n]?.group ?? '', () => []).add(n);
        }
        final groupKeys = groups.keys.toList()
          ..sort((a, b) {
            if (a.isEmpty) return 1;
            if (b.isEmpty) return -1;
            return a.compareTo(b);
          });

        return ListView(
          padding: const EdgeInsets.all(10),
          children: [
            Row(children: [
              Expanded(
                child: Text('اختيار الفقرات',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              StatusChip(
                  label: '${c.chosen.length} / ${HaaraController.kCatCount}',
                  color: c.catsReady ? t.correct : t.gold,
                  icon: Icons.check_circle),
            ]),
            const SizedBox(height: 2),
            Text('اختار ${HaaraController.kCatCount} فقرات للعبة.', style: const TextStyle(fontSize: 13)),
            if (valid.length < HaaraController.kCatCount)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Panel(
                  border: t.wrong,
                  child: Text(
                      'الفقرات الصالحة (${valid.length}) أقل من ${HaaraController.kCatCount}. زوّد المحتوى من "إدارة المحتوى" الأول '
                      '(كل فقرة محتاجة سؤالين على الأقل من كل مستوى نقاط).'),
                ),
              ),
            for (final g in groupKeys) ...[
              const SizedBox(height: 10),
              Row(children: [
                Icon(iconFor(data.groupIcons[g]), color: t.primary, size: 22),
                const SizedBox(width: 6),
                Text(g.isEmpty ? 'فقرات بدون فئة' : g,
                    style: TextStyle(fontWeight: FontWeight.w900, color: t.secondary, fontSize: 16)),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final n in groups[g]!) _tile(c, t, n, data.sections[n]),
              ]),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(error!, style: TextStyle(color: t.wrong, fontWeight: FontWeight.w800)),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: (!c.catsReady || busy)
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await c.drawQuestions();
                      } on InsufficientContent catch (e) {
                        setState(() => error = e.message);
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
              icon: const Icon(Icons.shuffle),
              label: const Text('سحب الأسئلة والمتابعة'),
            ),
          ],
        );
      },
    );
  }

  Widget _tile(HaaraController c, Tk t, String name, Section? sec) {
    final on = c.chosen.contains(name);
    final full = !on && c.chosen.length >= HaaraController.kCatCount;
    return Opacity(
      opacity: full ? 0.5 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: full ? null : () => c.toggleCat(name),
        child: Container(
          width: 104,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: on ? tint(t.gold, 0.22) : t.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? t.gold : tint(t.text, 0.15), width: on ? 3 : 1),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(children: [
              SectionImage(mediaId: sec?.mediaId, iconKey: sec?.icon, size: 56),
              if (on)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Icon(Icons.check_circle, color: t.correct, size: 20),
                ),
            ]),
            const SizedBox(height: 4),
            Text(name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

class _AidsStep extends StatelessWidget {
  final HaaraController c;
  const _AidsStep({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        Text('اختيار المساعدات', style: Theme.of(context).textTheme.headlineSmall),
        const Text('كل فريق يختار 3 مساعدات من 8 (ممكن يختاروا مختلف)، وكل مساعدة تُستخدم مرة واحدة.'),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 600 ? 2 : 1;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var team = 0; team < 2; team++)
                SizedBox(
                  width: cols == 2 ? (box.maxWidth - 12) / 2 : box.maxWidth,
                  child: Panel(
                    border: t.team(team),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${c.teams[team]} (${c.aidSel[team].length}/3)',
                            style: TextStyle(
                                fontWeight: FontWeight.w900, color: t.team(team), fontSize: 18)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 8, runSpacing: 6, children: [
                          for (final k in kAidOrder)
                            AidButton(
                              label: kAidNames[k]!,
                              color: aidColor(k),
                              selected: c.aidSel[team].contains(k),
                              onTap: (c.aidSel[team].contains(k) || c.aidSel[team].length < 3)
                                  ? () => c.toggleAidSel(team, k)
                                  : null,
                            ),
                        ]),
                      ],
                    ),
                  ),
                ),
            ],
          );
        }),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: c.aidsReady ? c.confirmAids : null,
          icon: const Icon(Icons.play_arrow),
          label: const Text('ابدأ اللعب'),
        ),
      ],
    );
  }
}


// ───────────── لوحة الأسئلة ─────────────

class _BoardStep extends StatelessWidget {
  final HaaraController c;
  const _BoardStep({required this.c});

  static int _lvl(String col) => kColors.indexOf(col);

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final cats = c.allChosen;
    return FutureBuilder<Map<String, Section>>(
      future: SectionRepo.all(),
      builder: (context, snap) {
        final secs = snap.data ?? const <String, Section>{};
        // الفريق الأول على اليمين والتاني على الشمال دايماً.
        return Directionality(
          textDirection: TextDirection.rtl,
          child: LayoutBuilder(builder: (context, box) {
            final nRows = ((cats.length) / 3).ceil().clamp(1, 3);
            final rowH = ((box.maxHeight - 10 - 58 - 6 * nRows) / nRows).clamp(90.0, 420.0);
            final rows = <Widget>[];
            for (var i = 0; i < cats.length; i += 3) {
              final chunk = cats.sublist(i, (i + 3).clamp(0, cats.length));
              rows.add(Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SizedBox(
                  height: rowH,
                  child: Row(children: [
                    for (var k = 0; k < 3; k++) ...[
                      if (k > 0) const SizedBox(width: 8),
                      Expanded(
                        child: k < chunk.length
                            ? _card(context, t, chunk[k], secs[chunk[k]])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ]),
                ),
              ));
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Column(
                children: [
                  _turnBar(t),
                  const SizedBox(height: 6),
                  Expanded(
                    child: c.allDone
                        ? Center(
                            child: Panel(
                              border: t.gold,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('خلصت كل الأسئلة',
                                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                                  const SizedBox(height: 8),
                                  FinishGameButton(c: c),
                                ],
                              ),
                            ),
                          )
                        : SingleChildScrollView(child: Column(children: rows)),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 58,
                    child: Row(children: [
                      _teamBar(context, t, 0),
                      const SizedBox(width: 8),
                      _teamBar(context, t, 1),
                    ]),
                  ),
                ],
              ),
            );
          }),
        );
      },
    );
  }

  /// شريط الدور فوق.
  Widget _turnBar(Tk t) {
    final remaining = c.qs.where((q) => !q.done).length;
    final base = t.team(c.turn);
    return SizedBox(
      height: 26,
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.allDone ? t.neutral : base,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: t.gold, width: 2),
          ),
          child: Text(c.allDone ? 'انتهت الأسئلة' : 'دور فريق : ${c.teams[c.turn]}',
              style: TextStyle(
                  color: Tk.onColor(c.allDone ? t.neutral : base),
                  fontWeight: FontWeight.w900,
                  fontSize: 13)),
        ),
        const Spacer(),
        Text('الأسئلة المتبقية: $remaining',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
      ]),
    );
  }

  /// شريط فريق تحت: الاسم + النقاط (+/−) + دواير المساعدات.
  Widget _teamBar(BuildContext context, Tk t, int team) {
    final base = t.team(team);
    final active = !c.allDone && c.turn == team;
    Widget step(IconData icon, int d) => InkWell(
          customBorder: const CircleBorder(),
          onTap: () => c.adjust(team, d),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Icon(icon, size: 20, color: base),
          ),
        );
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? t.gold : tint(t.text, 0.15), width: active ? 3 : 1),
        ),
        child: Row(children: [
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
              decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(12)),
              child: Text(c.teams[team],
                  style: TextStyle(color: Tk.onColor(base), fontWeight: FontWeight.w900, fontSize: 12)),
            ),
            Row(mainAxisSize: MainAxisSize.min, children: [
              step(Icons.remove_circle, -50),
              SizedBox(
                width: 44,
                child: Text('${c.pts[team]}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              ),
              step(Icons.add_circle, 50),
            ]),
          ]),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(spacing: 5, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final k in kAidOrder)
                if (c.aidSel[team].contains(k))
                  if (k == 'mutab')
                    _AidDot(
                      k: k,
                      size: 28,
                      on: c.mutab && c.turn == team,
                      used: c.aidUsed[team].contains(k),
                      onTap: (active && (c.mutab || c.aidAvailable(team, 'mutab')))
                          ? c.toggleMutab
                          : null,
                    )
                  else
                    _AidDot(k: k, used: c.aidUsed[team].contains(k), size: 28),
            ]),
          ),
        ]),
      ),
    );
  }

  /// كارت الفقرة (زي التصميم القديم): الاسم فوق، عمود أزرار على كل جنب، وصورة الفقرة في النص.
  /// الفريق الأول على اليمين والتاني على الشمال.
  Widget _card(BuildContext context, Tk t, String cat, Section? sec) {
    return LayoutBuilder(builder: (context, cons) {
      final compact = cons.maxHeight < 150 || cons.maxWidth < 240;
      final pw = (cons.maxWidth * 0.2).clamp(48.0, 150.0);
      return Container(
        padding: EdgeInsets.all(compact ? 3 : 6),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tint(t.text, 0.15)),
          boxShadow: [
            BoxShadow(color: t.primary.withAlpha(40), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(children: [
          Text(cat,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 14 : 18, fontWeight: FontWeight.bold)),
          SizedBox(height: compact ? 2 : 4),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _pills(t, 0, cat, compact, pw),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 8),
                  child: SectionPicture(mediaId: sec?.mediaId, iconKey: sec?.icon),
                ),
              ),
              _pills(t, 1, cat, compact, pw),
            ]),
          ),
        ]),
      );
    });
  }

  /// عمود أزرار فريق واحد في فقرة (100 / 200 / 300 بتدرج لون الفريق).
  Widget _pills(Tk t, int team, String cat, bool compact, double pw) {
    final myTurn = !c.allDone && c.turn == team;
    return Container(
      width: pw,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: myTurn ? t.gold : Colors.transparent, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var k = 0; k < kColors.length; k++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: compact ? 1.5 : 2),
              child: _cell(t, team, cat, kColors[k], myTurn, compact, pw),
            ),
          ),
      ]),
    );
  }

  Widget _cell(Tk t, int team, String cat, String col, bool myTurn, bool compact, double pw) {
    final i = c.qs.indexWhere((q) => q.team == team && q.cat == cat && q.color == col);
    final done = i < 0 || c.qs[i].done;
    final bg = done ? tint(t.text, 0.12) : t.levelColor(_lvl(col));
    final fg = done ? t.muted : t.onLevelColor(_lvl(col));
    final enabled = !done && myTurn;
    return Opacity(
      opacity: (!done && !myTurn) ? 0.35 : 1,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? () => c.openQuestion(i) : null,
          child: Center(
            child: done
                ? Icon(Icons.check, color: fg, size: 22)
                : Text('${kHaaraBase[col]}',
                    style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: compact ? 15 : (pw >= 100 ? 26 : 20))),
          ),
        ),
      ),
    );
  }
}

// ───────────── شاشة السؤال ─────────────

String _ansLabel(HaaraController c, String w, int opp) {
  if (c.mode == 'normal') return w;
  if (c.mode == 'steal' && c.stealStage == 0) return w;
  return '$w (${c.teams[opp]})';
}

class _QuestionStep extends StatelessWidget {
  final HaaraController c;
  const _QuestionStep({required this.c});

  Future<void> _useAid(BuildContext context, String key) async {
    final ok = await confirmDialog(context, 'تستخدم "${kAidNames[key]}"؟ (مرة واحدة فقط في اللعبة)');
    if (ok) c.useAid(key);
  }

  String _signed(int v) => v > 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final q = c.qs[c.cur];
    final team = c.turn;
    final opp = 1 - team;
    final points = kHaaraBase[q.color]!;
    final qColor = t.levelColor(kColors.indexOf(q.color));

    // دايرة مساعدة لفريق معيّن، ومعاها تحديد هل تتضغط دلوقتي.
    Widget dot(int tm, String k) {
      final used = c.aidUsed[tm].contains(k);
      if (k == 'mutab') {
        return _AidDot(
          k: k,
          size: 32,
          showLabel: true,
          on: c.mutab && tm == team,
          used: used && !(c.mutab && tm == team),
        );
      }
      VoidCallback? tap;
      if (!c.resolved && !used) {
        if (tm == team && kOwnAids.contains(k)) {
          tap = () => _useAid(context, k);
        } else if (tm == opp && kOppAids.contains(k) && !(k == 'steal' && !c.canSteal)) {
          tap = () => _useAid(context, k);
        }
      }
      return _AidDot(k: k, size: 32, showLabel: true, used: used, onTap: tap);
    }

    Widget teamBox(int tm) {
      final base = t.team(tm);
      final isTurn = tm == team;
      return Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isTurn ? t.gold : base, width: isTurn ? 3 : 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(c.teams[tm],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, color: base, fontSize: 13)),
            ),
            Text('${c.pts[tm]}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
          Text(isTurn ? 'وسائل المساعدة (دوره)' : 'وسائل المساعدة',
              style: TextStyle(fontSize: 10, color: t.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            runSpacing: 4,
            children: [
              for (final k in kAidOrder)
                if (c.aidSel[tm].contains(k)) dot(tm, k),
            ],
          ),
        ]),
      );
    }

    // ───── الجانب: الفريقين + بدء الوقت ─────
    final side = SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListenableBuilder(
          listenable: c.timer,
          builder: (context, _) => Column(children: [
            teamBox(0),
            const SizedBox(height: 6),
            teamBox(1),
          ]),
        ),
        const SizedBox(height: 6),
        ListenableBuilder(
          listenable: c.timer,
          builder: (context, _) => c.timer.started
              ? OutlinedButton.icon(
                  onPressed: c.resolved ? null : c.timer.reset,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('إعادة الوقت'),
                )
              : FilledButton.icon(
                  onPressed: c.resolved ? null : c.timer.start,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('بدء الوقت'),
                ),
        ),
        if (c.aidSel[opp].contains('steal') && !c.aidUsed[opp].contains('steal'))
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('اخطف بسرعة بتتفتح بعد 10 ثواني من بدء الوقت لو الفريق ما استخدمش مساعدة. الفريق الأصلي يجاوب الأول؛ لو صح بتضيع على الخصم، ولو غلط الخصم يجاوب.',
                style: TextStyle(fontSize: 10)),
          ),
        if (c.callVisible) ...[
          const SizedBox(height: 6),
          TimerPanel(controller: c.callTimer, label: 'كلم الطوارئ (30 ثانية)', compact: true),
        ],
        if (c.qAids.contains('second'))
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('فرصة تانية: الفريق يجاوب مرتين، والنقاط لو أي إجابة صحيحة.',
                style: TextStyle(fontSize: 10)),
          ),
      ]),
    );

    // ───── شريط الوقت فوق السؤال ─────
    final timerBar = ListenableBuilder(
      listenable: c.timer,
      builder: (context, _) {
        final tm = c.timer;
        final low = tm.started && !tm.expired && tm.remainingMs <= 10000;
        final color = (tm.expired || low) ? t.wrong : t.primary;
        return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: color, width: 2.5),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(fmtMs(tm.remainingMs),
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: 6),
              IconButton.filled(
                visualDensity: VisualDensity.compact,
                tooltip: tm.running ? 'إيقاف مؤقت' : 'استمرار',
                onPressed: tm.running
                    ? tm.pause
                    : ((tm.started && !tm.expired && !c.resolved) ? tm.resume : null),
                icon: Icon(tm.running ? Icons.pause : Icons.play_arrow),
              ),
              if (tm.expired)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('انتهى الوقت',
                      style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                ),
            ]),
          ),
        ]);
      },
    );

    // ───── منطقة السؤال ─────
    final questionBox = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: qColor, width: 3),
      ),
      child: Column(children: [
        Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.center, children: [
          StatusChip(label: q.cat, color: t.primary, icon: Icons.category),
          StatusChip(label: '$points نقطة', color: qColor, icon: Icons.stars),
          if (c.mode != 'normal')
            StatusChip(
                label: c.mode == 'mine'
                    ? 'ارمي لغم: ${c.teams[opp]} بيجاوب'
                    : (c.stealStage == 0
                        ? 'اخطف بسرعة: ${c.teams[team]} بيجاوب الأول'
                        : 'اخطف بسرعة: ${c.teams[opp]} بيجاوب'),
                color: t.secondary,
                icon: Icons.warning_amber),
          for (final k in [...c.qAids, ...c.oppAids])
            StatusChip(label: kAidNames[k]!, color: aidColor(k)),
        ]),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(q.item.text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.4)),
                if (q.item.mediaId != null) ...[
                  const SizedBox(height: 8),
                  MediaView(mediaId: q.item.mediaId, height: 180),
                ],
                if (c.answerShown) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: tint(t.correct, 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.correct, width: 2),
                    ),
                    child: Text('الإجابة: ${q.item.answer ?? ''}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ]),
    );

    // ───── الأزرار تحت ─────
    final hasAnswer = (q.item.answer ?? '').trim().isNotEmpty;
    final answerBtn = !hasAnswer
        ? const SizedBox.shrink()
        : OutlinedButton.icon(
      onPressed: c.toggleAnswer,
      icon: Icon(c.answerShown ? Icons.visibility_off : Icons.visibility),
      label: Text(c.answerShown ? 'إخفاء' : 'الإجابة'),
    );
    final bottom = c.resolved
        ? Row(children: [
            Expanded(
              child: Text(
                  '${c.teams[0]} ${_signed(c.lastDelta[0])}  |  ${c.teams[1]} ${_signed(c.lastDelta[1])}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            ),
            answerBtn,
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: c.backToBoard,
              icon: const Icon(Icons.grid_view),
              label: const Text('اللوحة'),
            ),
          ])
        : Row(children: [
            answerBtn,
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: t.correct),
                onPressed: () => c.resolve(true),
                icon: const Icon(Icons.check_circle),
                label: Text(_ansLabel(c, 'صحيحة', opp)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: t.wrong),
                onPressed: () => c.resolve(false),
                icon: const Icon(Icons.cancel),
                label: Text(_ansLabel(c, 'خاطئة', opp)),
              ),
            ),
          ]);

    final main = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      timerBar,
      const SizedBox(height: 6),
      Expanded(child: questionBox),
      const SizedBox(height: 6),
      bottom,
    ]);

    // الجانب على اليمين (RTL): الفريقين والمساعدات، والسؤال على الشمال.
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: 210, child: side),
          const SizedBox(width: 8),
          Expanded(child: main),
        ]),
      ),
    );
  }
}
