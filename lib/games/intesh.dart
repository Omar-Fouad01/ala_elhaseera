import 'dart:async';

import 'package:flutter/material.dart';

import '../core/sound.dart';
import '../core/tokens.dart';
import '../core/util.dart';
import '../data/bank_repo.dart';
import '../data/models.dart';
import '../session/session_service.dart';
import '../ui/layout.dart';
import '../ui/timer.dart';
import '../ui/widgets.dart';
import 'game_base.dart';

class IntheshController extends GameController {
  IntheshController(SessionService s, int i) : super(s, i) {
    timer = TimerController(60000, onPersist: _persist);
  }

  late final TimerController timer;

  /// play | summary | cont | final
  String phase = 'play';
  /// 30 سؤال: 10 لكل جولة. الفريقين في نفس الجولة بياخدوا نفس الأسئلة، والجولات مختلفة.
  List<BankItem> allQs = [];
  List<BankItem> get qs {
    if (allQs.length < 30) return allQs; // جلسات قديمة محفوظة بـ10 أسئلة
    return allQs.sublist(round * 10, round * 10 + 10);
  }

  List<int> chosen = [0, 0];
  int round = 0;
  int turnIdx = 0;
  int qi = 0;
  List<String> marks = [];
  Map<String, List<int>> results = {}; // "r-t" -> [صحيح, خطأ, تخطي]
  List<int> roundWinner = [-2, -2, -2]; // -2 لم تُلعب، -1 تعادل
  bool skippedRound3 = false;

  @override
  List<int> get scores {
    var a = 0;
    var b = 0;
    for (final w in roundWinner) {
      if (w == 0) a++;
      if (w == 1) b++;
    }
    return [a, b];
  }

  void _persist() => session.saveGameState(index, encode(), scores);

  static Future<IntheshController> load(SessionService s, int idx) async {
    final c = IntheshController(s, idx);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) {
      c.restore(saved);
    } else {
      c.allQs = await BankRepo.drawRandom('intesh', 30);
      c.chosen = [rng.nextInt(2), rng.nextInt(2)];
      c.marks = List<String>.filled(10, '');
      c.timer.configure(60000);
      await c.registerDraw('intesh', c.allQs.map((e) => e.id).toList());
    }
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'phase': phase,
        'qs': allQs.map((e) => e.toJson()).toList(),
        'chosen': chosen,
        'round': round,
        'turnIdx': turnIdx,
        'qi': qi,
        'marks': marks,
        'results': results,
        'roundWinner': roundWinner,
        'skipped3': skippedRound3,
        'timer': timer.toJson(),
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    phase = j['phase'] as String;
    allQs = (j['qs'] as List)
        .map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    chosen = (j['chosen'] as List).map((e) => e as int).toList();
    round = j['round'] as int;
    turnIdx = j['turnIdx'] as int;
    qi = j['qi'] as int;
    marks = (j['marks'] as List).map((e) => e.toString()).toList();
    results = (j['results'] as Map)
        .map((k, v) => MapEntry(k.toString(), (v as List).map((e) => e as int).toList()));
    roundWinner = (j['roundWinner'] as List).map((e) => e as int).toList();
    skippedRound3 = j['skipped3'] == true;
    timer.restore(Map<String, dynamic>.from(j['timer'] as Map));
    finished = j['finished'] == true;
  }

  /// الفريق صاحب الدور الحالي: الجولة 1 و3 يبدأ البادئ، الجولة 2 بالعكس.
  int get firstTeam {
    final s = startTeam < 0 ? 0 : startTeam;
    return round == 1 ? 1 - s : s;
  }

  int get playingTeam => turnIdx == 0 ? firstTeam : 1 - firstTeam;

  String playerLabel(int team) {
    if (round == 2) return teams[team];
    final pi = round == 0 ? chosen[team] : 1 - chosen[team];
    return session.s.players[team][pi];
  }

  int get seconds => 60;

  List<int> get turnCounts {
    var c = 0, w = 0, s = 0;
    for (final m in marks) {
      if (m == 'c') c++;
      if (m == 'w') w++;
      if (m == 's') s++;
    }
    return [c, w, s];
  }

  void mark(String m) {
    if (phase != 'play' || qi >= qs.length) return;
    marks[qi] = m;
    qi++;
    Sound.play(m == 'c' ? 'correct' : (m == 'w' ? 'wrong' : 'transition'));
    if (qi >= qs.length) {
      endTurn();
    } else {
      commit();
    }
  }

  void endTurn() {
    if (phase != 'play') return;
    timer.pause();
    results['$round-$turnIdx'] = turnCounts;
    phase = 'summary';
    commit();
  }

  void _startTurn() {
    qi = 0;
    marks = List<String>.filled(qs.length, '');
    timer.configure(seconds * 1000);
    phase = 'play';
  }

  void afterSummary() {
    if (phase != 'summary') return;
    if (turnIdx == 0) {
      turnIdx = 1;
      _startTurn();
      commit();
      return;
    }
    // انتهت الجولة: تحديد فائزها
    // results مرتبطة بترتيب الأدوار؛ نحولها لنقاط فريق0/فريق1
    final first = results['$round-0']![0];
    final second = results['$round-1']![0];
    final t0 = firstTeam == 0 ? first : second;
    final t1 = firstTeam == 0 ? second : first;
    roundWinner[round] = t0 == t1 ? -1 : (t0 > t1 ? 0 : 1);
    if (round == 1 && roundWinner[0] >= 0 && roundWinner[0] == roundWinner[1]) {
      phase = 'cont';
    } else if (round == 2) {
      phase = 'final';
    } else {
      round++;
      turnIdx = 0;
      _startTurn();
    }
    commit();
  }

  /// نكمل للجولة الثالثة.
  void continueToRound3() {
    if (phase != 'cont') return;
    round = 2;
    turnIdx = 0;
    _startTurn();
    commit();
  }

  /// اتحسمت: تخطي الجولة الثالثة.
  void skipRound3() {
    if (phase != 'cont') return;
    skippedRound3 = true;
    phase = 'final';
    commit();
  }

  int? get gameWinner => winnerOf(scores);

  /// نقاط فريق في جولة (من المحفوظ) أو null.
  int? teamCorrect(int r, int team) {
    final f = r == 1 ? 1 - (startTeam < 0 ? 0 : startTeam) : (startTeam < 0 ? 0 : startTeam);
    final turn = team == f ? 0 : 1;
    final res = results['$r-$turn'];
    return res?[0];
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }
}

class IntheshGame extends StatelessWidget {
  final SessionService session;
  final int index;
  const IntheshGame({super.key, required this.session, required this.index});

  @override
  Widget build(BuildContext context) {
    return GameLoader<IntheshController>(
      create: () => IntheshController.load(session, index),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          switch (c.phase) {
            case 'summary':
              return _Summary(c: c);
            case 'cont':
              return _Continue(c: c);
            case 'final':
              return _Final(c: c);
            default:
              return _Play(c: c);
          }
        },
      ),
    );
  }
}

class _Play extends StatefulWidget {
  final IntheshController c;
  const _Play({required this.c});
  @override
  State<_Play> createState() => _PlayState();
}

class _PlayState extends State<_Play> {
  @override
  void initState() {
    super.initState();
    widget.c.timer.addListener(_check);
  }

  @override
  void dispose() {
    widget.c.timer.removeListener(_check);
    super.dispose();
  }

  void _check() {
    // عند انتهاء الوقت تظهر نتيجة الدور (ده سلوك منصوص عليه في اللعبة).
    if (widget.c.timer.expired && widget.c.phase == 'play') {
      scheduleMicrotask(widget.c.endTurn);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final t = context.tk;
    final team = c.playingTeam;
    final q = c.qi < c.qs.length ? c.qs[c.qi] : null;

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          StatusChip(label: 'الجولة ${c.round + 1} من 3', color: t.primary, icon: Icons.flag),
          StatusChip(
              label: '${c.teams[team]} — ${c.playerLabel(team)}',
              color: t.team(team),
              icon: Icons.person),
          StatusChip(
              label: 'السؤال ${(c.qi + 1).clamp(1, c.qs.length)} من ${c.qs.length}',
              color: t.gold,
              icon: Icons.help_outline),
        ]),
        const SizedBox(height: 10),
        if (q != null) ...[
          Panel(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              Text(q.text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.4)),
              if (q.mediaId != null) ...[
                const SizedBox(height: 8),
                MediaView(mediaId: q.mediaId),
              ],
            ]),
          ),
          const SizedBox(height: 8),
          Panel(
            border: t.correct,
            child: Text('الإجابة: ${q.answer ?? ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: t.correct),
              onPressed: () => c.mark('c'),
              icon: const Icon(Icons.check_circle),
              label: const Text('صحيحة'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: t.wrong),
              onPressed: () => c.mark('w'),
              icon: const Icon(Icons.cancel),
              label: const Text('خاطئة'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: t.neutral),
              onPressed: () => c.mark('s'),
              icon: const Icon(Icons.skip_next),
              label: const Text('تخطي'),
            ),
          ),
        ]),
      ],
    );

    final counts = c.turnCounts;
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreBar(names: c.teams, scores: c.scores, active: team),
        const SizedBox(height: 8),
        TimerPanel(controller: c.timer, label: 'وقت ${c.teams[team]}'),
        const SizedBox(height: 8),
        Panel(
          child: Text('صحيحة ${counts[0]} • خاطئة ${counts[1]} • تخطي ${counts[2]}',
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            if (await confirmDialog(context, 'تنهي دور ${c.teams[team]} دلوقتي؟')) c.endTurn();
          },
          icon: const Icon(Icons.stop_circle_outlined),
          label: const Text('إنهاء الدور'),
        ),
      ],
    );
    return TwoPane(main: main, side: side);
  }
}

class _Summary extends StatelessWidget {
  final IntheshController c;
  const _Summary({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final team = c.playingTeam;
    final r = c.results['${c.round}-${c.turnIdx}']!;
    final heard = r[0] + r[1] + r[2];
    final roundDone = c.turnIdx == 1;
    int? t0, t1;
    if (roundDone) {
      final first = c.results['${c.round}-0']![0];
      final second = c.results['${c.round}-1']![0];
      t0 = c.firstTeam == 0 ? first : second;
      t1 = c.firstTeam == 0 ? second : first;
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Panel(
            border: t.team(team),
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('نتيجة دور ${c.teams[team]}',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: t.team(team))),
                const SizedBox(height: 10),
                _row('الأسئلة اللي اتسمعت', heard),
                _row('الإجابات الصحيحة', r[0]),
                _row('الإجابات الخاطئة', r[1]),
                _row('التخطي', r[2]),
                _row('النقاط', r[0]),
                if (roundDone) ...[
                  const Divider(height: 24),
                  Text(
                    t0 == t1
                        ? 'الجولة ${c.round + 1}: تعادل (${c.teams[0]} $t0 - ${c.teams[1]} $t1)'
                        : 'فائز الجولة ${c.round + 1}: ${c.teams[t0! > t1! ? 0 : 1]} ($t0 - $t1)',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: c.afterSummary,
                  icon: const Icon(Icons.arrow_back),
                  label: Text(roundDone ? 'متابعة' : 'دور الفريق التاني'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String label, int v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 18))),
          Text('$v', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        ]),
      );
}

class _Continue extends StatelessWidget {
  final IntheshController c;
  const _Continue({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final w = c.roundWinner[0];
    return Center(
      child: Panel(
        border: t.gold,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${c.teams[w]} كسب أول جولتين',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Wrap(spacing: 12, children: [
              FilledButton.icon(
                onPressed: c.continueToRound3,
                icon: const Icon(Icons.play_arrow),
                label: const Text('نكمل'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: t.secondary),
                onPressed: c.skipRound3,
                icon: const Icon(Icons.flag),
                label: const Text('اتحسمت'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Final extends StatelessWidget {
  final IntheshController c;
  const _Final({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final w = c.gameWinner;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Panel(
            border: t.gold,
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('نتيجة اللعبة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                for (var r = 0; r < 3; r++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(
                      c.roundWinner[r] == -2
                          ? 'الجولة ${r + 1}: لم تُلعب'
                          : 'الجولة ${r + 1}: ${c.teams[0]} ${c.teamCorrect(r, 0) ?? 0} - ${c.teams[1]} ${c.teamCorrect(r, 1) ?? 0}'
                              '  (${c.roundWinner[r] == -1 ? 'تعادل' : c.teams[c.roundWinner[r]]})',
                      style: const TextStyle(fontSize: 17),
                    ),
                  ),
                const Divider(height: 22),
                Text('الجولات: ${c.teams[0]} ${c.scores[0]} - ${c.teams[1]} ${c.scores[1]}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(w == null ? 'تعادل: نقطة لكل فريق' : 'الفائز: ${c.teams[w]}',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: t.gold)),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: c.finished ? null : () => c.finish(w),
                  icon: const Icon(Icons.flag),
                  label: const Text('إنهاء اللعبة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
