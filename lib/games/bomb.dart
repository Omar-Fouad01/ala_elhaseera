import 'package:flutter/material.dart';

import '../core/sound.dart';
import '../core/tokens.dart';
import '../core/util.dart';
import '../data/bank_repo.dart';
import '../data/models.dart';
import '../session/scoring.dart';
import '../session/session_service.dart';
import '../ui/layout.dart';
import '../ui/timer.dart';
import '../ui/widgets.dart';
import 'game_base.dart';

const Map<String, String> kBombAids = {
  'remove': 'حذف اجابتين',
  'two': 'جاوب جوابين',
};

/// قنبلة موقوتة: 8 أسئلة، كل سؤال 4 اختيارات (صحيحة + خاطئة من المقدّم + إجابتين من لاعبي الفريق الخصم).
class BombController extends GameController {
  BombController(SessionService s, int i) : super(s, i) {
    timer = TimerController(30000, onPersist: _persist);
  }

  late final TimerController timer;

  /// aids | entry | select | reveal
  String phase = 'aids';
  List<String?> aidChoice = [null, null];
  List<bool> aidUsed = [false, false];
  List<BankItem> qs = [];
  int qi = 0;
  int entryStep = 0;
  List<String> entered = ['', ''];
  List<Map<String, String>> options = []; // {text, kind}
  Set<int> removed = {};
  bool twoAnswers = false;
  int chosen = -1; // -2 = لا توجد إجابة صحيحة (جاوب جوابين)
  List<int> pts = [0, 0];

  @override
  List<int> get scores => pts;

  void _persist() => session.saveGameState(index, encode(), scores);

  /// الفريق صاحب الدور في السؤال الحالي: يتبادلوا بدءاً من الفريق البادئ.
  int get turn => ((startTeam < 0 ? 0 : startTeam) + qi) % 2;
  int get opp => 1 - turn;
  bool get isLast => qi == qs.length - 1;

  static Future<BombController> load(SessionService s, int idx) async {
    final c = BombController(s, idx);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) {
      c.restore(saved);
    } else {
      c.qs = await BankRepo.drawRandom('bomb', 8);
      await c.registerDraw('bomb', c.qs.map((e) => e.id).toList());
    }
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'phase': phase,
        'aidChoice': aidChoice,
        'aidUsed': aidUsed,
        'qs': qs.map((e) => e.toJson()).toList(),
        'qi': qi,
        'entryStep': entryStep,
        'entered': entered,
        'options': options,
        'removed': removed.toList(),
        'two': twoAnswers,
        'chosen': chosen,
        'pts': pts,
        'timer': timer.toJson(),
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    phase = j['phase'] as String;
    aidChoice = (j['aidChoice'] as List).map((e) => e as String?).toList();
    aidUsed = (j['aidUsed'] as List).map((e) => e == true).toList();
    qs = (j['qs'] as List)
        .map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    qi = j['qi'] as int;
    entryStep = j['entryStep'] as int;
    entered = (j['entered'] as List).map((e) => e.toString()).toList();
    options = (j['options'] as List)
        .map((e) => Map<String, String>.from(e as Map))
        .toList();
    removed = (j['removed'] as List).map((e) => e as int).toSet();
    twoAnswers = j['two'] == true;
    chosen = j['chosen'] as int;
    pts = (j['pts'] as List).map((e) => e as int).toList();
    timer.restore(Map<String, dynamic>.from(j['timer'] as Map));
    finished = j['finished'] == true;
  }

  void pickAid(int team, String key) {
    aidChoice[team] = key;
    commit();
  }

  bool get aidsReady => aidChoice[0] != null && aidChoice[1] != null;

  void startQuestions() {
    if (!aidsReady) return;
    _setup();
    commit();
  }

  void _setup() {
    entered = ['', ''];
    entryStep = 0;
    options = [];
    removed = {};
    twoAnswers = false;
    chosen = -1;
    phase = 'entry';
    timer.configure(30000);
  }

  void submitEntry(String text) {
    entered[entryStep] = text.trim();
    if (entryStep == 0) {
      entryStep = 1;
      timer.configure(30000);
    } else {
      final q = qs[qi];
      options = shuffled<Map<String, String>>([
        {'text': q.answer ?? '', 'kind': 'correct'},
        {'text': q.extraText('wrong') ?? '', 'kind': 'wrong'},
        {'text': entered[0], 'kind': 'opp'},
        {'text': entered[1], 'kind': 'opp'},
      ]);
      phase = 'select';
      timer.configure(30000); // المقدّم يضغط "بدء الوقت" يدوياً
    }
    commit();
  }

  bool get canUseAid => phase == 'select' && aidChoice[turn] != null && !aidUsed[turn];

  void useAid() {
    if (!canUseAid) return;
    final key = aidChoice[turn]!;
    aidUsed[turn] = true;
    if (key == 'remove') {
      // يحذف اثنتين من الثلاث إجابات الخاطئة، ولا يحذف الصحيحة أبداً.
      final wrongIdx = <int>[
        for (var i = 0; i < options.length; i++)
          if (options[i]['kind'] != 'correct') i
      ];
      removed = shuffled(wrongIdx).take(2).toSet();
    } else {
      twoAnswers = true;
    }
    commit();
  }

  void choose(int i) {
    if (phase != 'select' || removed.contains(i)) return;
    final kind = options[i]['kind']!;
    if (twoAnswers && kind != 'correct') return;
    chosen = i;
    final d = bombDelta(kind, turn);
    pts[0] += d[0];
    pts[1] += d[1];
    timer.pause();
    phase = 'reveal';
    Sound.play(kind == 'correct' ? 'correct' : 'wrong');
    commit();
  }

  /// جاوب جوابين: لا توجد إجابة صحيحة بين الاثنتين.
  void noneCorrect() {
    if (phase != 'select' || !twoAnswers) return;
    chosen = -2;
    timer.pause();
    phase = 'reveal';
    Sound.play('wrong');
    commit();
  }

  Future<void> next() async {
    if (phase != 'reveal') return;
    if (isLast) {
      await finish(winnerOf(pts));
    } else {
      qi++;
      _setup();
      commit();
    }
  }

  void adjust(int team, int delta) {
    pts[team] += delta;
    commit();
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }
}

class BombGame extends StatelessWidget {
  final SessionService session;
  final int index;
  const BombGame({super.key, required this.session, required this.index});

  @override
  Widget build(BuildContext context) {
    return GameLoader<BombController>(
      create: () => BombController.load(session, index),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          switch (c.phase) {
            case 'aids':
              return _Aids(c: c);
            case 'entry':
              return _Entry(key: ValueKey('entry-${c.qi}-${c.entryStep}'), c: c);
            default:
              return _Select(c: c);
          }
        },
      ),
    );
  }
}

class _Aids extends StatelessWidget {
  final BombController c;
  const _Aids({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        Text('اختيار المساعدة', style: Theme.of(context).textTheme.headlineSmall),
        const Text('كل فريق يختار مساعدة واحدة من اثنتين، وتُستخدم مرة واحدة فقط في الـ 8 أسئلة.'),
        const SizedBox(height: 10),
        for (var team = 0; team < 2; team++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Panel(
              border: t.team(team),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.teams[team],
                      style: TextStyle(fontWeight: FontWeight.w900, color: t.team(team), fontSize: 18)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, children: [
                    for (final e in kBombAids.entries)
                      AidButton(
                        label: e.value,
                        color: aidColor(e.key),
                        selected: c.aidChoice[team] == e.key,
                        onTap: () => c.pickAid(team, e.key),
                      ),
                  ]),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: c.aidsReady ? c.startQuestions : null,
          icon: const Icon(Icons.play_arrow),
          label: const Text('ابدأ اللعبة'),
        ),
      ],
    );
  }
}

/// شاشة إدخال إجابة لاعب: معزولة، ما فيهاش أي إجابات تانية.
class _Entry extends StatefulWidget {
  final BombController c;
  const _Entry({super.key, required this.c});
  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  final TextEditingController tc = TextEditingController();

  @override
  void dispose() {
    tc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final t = context.tk;
    final team = c.opp;
    final player = c.session.s.players[team][c.entryStep];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatusChip(
                  label: 'السؤال ${c.qi + 1} من ${c.qs.length}', color: t.primary, icon: Icons.flag),
              const SizedBox(height: 8),
              Panel(
                border: t.team(team),
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  Text('$player (${c.teams[team]})',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: t.team(team))),
                  const SizedBox(height: 4),
                  const Text('اكتب إجابتك الخاصة. ممنوع تبص على أي إجابات تانية.'),
                  const SizedBox(height: 10),
                  Text(c.qs[c.qi].text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ]),
              ),
              const SizedBox(height: 10),
              TimerPanel(controller: c.timer, label: 'وقت الكتابة', compact: true),
              const SizedBox(height: 10),
              TextField(
                controller: tc,
                autofocus: false,
                style: const TextStyle(fontSize: 19),
                decoration: const InputDecoration(
                    border: OutlineInputBorder(), labelText: 'إجابتك'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: tc.text.trim().isEmpty ? null : () => c.submitEntry(tc.text),
                icon: const Icon(Icons.check),
                label: Text(c.entryStep == 0 ? 'تأكيد (اللاعب التاني بعده)' : 'تأكيد وعرض الاختيارات'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Select extends StatelessWidget {
  final BombController c;
  const _Select({required this.c});

  Color _kindColor(Tk t, String kind) {
    if (kind == 'correct') return t.correct;
    if (kind == 'wrong') return t.neutral; // بني/كافيه
    return t.wrong; // إجابات الفريق الخصم: أحمر
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final reveal = c.phase == 'reveal';
    final team = c.turn;

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          StatusChip(label: 'السؤال ${c.qi + 1} من ${c.qs.length}', color: t.primary, icon: Icons.flag),
          StatusChip(label: 'الدور: ${c.teams[team]}', color: t.team(team), icon: Icons.person),
          if (c.twoAnswers)
            StatusChip(label: 'جاوب جوابين', color: t.gold, icon: Icons.looks_two),
        ]),
        const SizedBox(height: 8),
        Panel(
          padding: const EdgeInsets.all(8),
          child: Text(c.qs[c.qi].text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 560 ? 2 : 1;
          const gap = 10.0;
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(spacing: gap, runSpacing: gap, children: [
            for (var i = 0; i < c.options.length; i++) _option(context, i, w, t, reveal),
          ]);
        }),
        if (c.twoAnswers && !reveal)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton.icon(
              onPressed: c.noneCorrect,
              icon: const Icon(Icons.close),
              label: const Text('ولا واحدة من الإجابتين صحيحة'),
            ),
          ),
        if (reveal)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FilledButton.icon(
              onPressed: c.finished ? null : c.next,
              icon: Icon(c.isLast ? Icons.flag : Icons.arrow_back),
              label: Text(c.isLast ? 'إنهاء اللعبة' : 'السؤال التالي'),
            ),
          ),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreBar(names: c.teams, scores: c.pts, active: team),
        const SizedBox(height: 8),
        TimerPanel(controller: c.timer, label: 'وقت الاختيار'),
        const SizedBox(height: 8),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('مساعدة ${c.teams[team]}',
                  style: TextStyle(fontWeight: FontWeight.w900, color: t.team(team))),
              const SizedBox(height: 4),
              if (c.aidChoice[team] != null)
                AidButton(
                  label: kBombAids[c.aidChoice[team]]!,
                  color: aidColor(c.aidChoice[team]!),
                  used: c.aidUsed[team],
                  onTap: c.canUseAid ? c.useAid : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text('تعديل يدوي للنقاط', style: TextStyle(fontWeight: FontWeight.w800)),
        ScorePanel(names: c.teams, scores: c.pts, onAdjust: c.adjust, active: team),
      ],
    );
    return TwoPane(main: main, side: side);
  }

  Widget _option(BuildContext context, int i, double width, Tk t, bool reveal) {
    final o = c.options[i];
    final kind = o['kind']!;
    final isRemoved = c.removed.contains(i);
    final disabledByTwo = c.twoAnswers && kind != 'correct';
    final color = reveal ? _kindColor(t, kind) : t.primary;
    String? tag;
    if (reveal) {
      tag = kind == 'correct'
          ? 'الإجابة الصحيحة'
          : (kind == 'wrong' ? 'إجابة المقدّم الخاطئة' : 'إجابة لاعب من ${c.teams[c.opp]}');
    }
    return SizedBox(
      width: width,
      child: Opacity(
        opacity: isRemoved ? 0.25 : 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: (reveal || isRemoved || disabledByTwo) ? null : () => c.choose(i),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: reveal ? tint(color, 0.22) : t.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color, width: c.chosen == i ? 5 : 2.5),
            ),
            child: Column(
              children: [
                Text(isRemoved ? '—' : o['text']!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                if (tag != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: StatusChip(
                        label: c.chosen == i ? '$tag • اختيار الفريق' : tag,
                        color: color,
                        icon: kind == 'correct' ? Icons.check_circle : Icons.cancel),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
