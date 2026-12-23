import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../data/bank_repo.dart';
import '../data/models.dart';
import '../session/scoring.dart';
import '../session/session_service.dart';
import '../ui/layout.dart';
import '../ui/timer.dart';
import '../ui/widgets.dart';
import 'game_base.dart';

/// اللهو الخفي: 3 جولات، كل جولة 5 تلميحات وإجابة. النقاط 3/2/1 بحسب عدد التلميحات الظاهرة.
class HiddenController extends GameController {
  HiddenController(SessionService s, int i) : super(s, i) {
    timer = TimerController(60000, onPersist: _persist);
  }

  late final TimerController timer;
  List<BankItem> qs = [];
  int round = 0;
  int shown = 1;
  bool answerShown = false;
  List<int> awardTeam = [-2, -2, -2]; // -2 لم تُحسم، -1 محدش جاوب
  List<int> awardPts = [0, 0, 0];
  List<int> pts = [0, 0];

  @override
  List<int> get scores => pts;

  void _persist() => session.saveGameState(index, encode(), scores);

  static Future<HiddenController> load(SessionService s, int idx) async {
    final c = HiddenController(s, idx);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) {
      c.restore(saved);
    } else {
      c.qs = await BankRepo.drawRandom('hidden', 3);
      await c.registerDraw('hidden', c.qs.map((e) => e.id).toList());
    }
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'qs': qs.map((e) => e.toJson()).toList(),
        'round': round,
        'shown': shown,
        'ans': answerShown,
        'awardTeam': awardTeam,
        'awardPts': awardPts,
        'pts': pts,
        'timer': timer.toJson(),
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    qs = (j['qs'] as List)
        .map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    round = j['round'] as int;
    shown = j['shown'] as int;
    answerShown = j['ans'] == true;
    awardTeam = (j['awardTeam'] as List).map((e) => e as int).toList();
    awardPts = (j['awardPts'] as List).map((e) => e as int).toList();
    pts = (j['pts'] as List).map((e) => e as int).toList();
    timer.restore(Map<String, dynamic>.from(j['timer'] as Map));
    finished = j['finished'] == true;
  }

  bool get isLast => round == qs.length - 1;

  void nextHint() {
    if (shown < 5) {
      shown++;
      commit();
    }
  }

  void toggleAnswer() {
    answerShown = !answerShown;
    commit();
  }

  /// تسجيل الجولة: team = 0/1 أو -1 (محدش جاوب). النقاط تلقائية.
  Future<void> award(int team) async {
    if (awardTeam[round] != -2) return;
    final p = team < 0 ? 0 : hiddenPoints(shown);
    awardTeam[round] = team;
    awardPts[round] = p;
    if (team >= 0) pts[team] += p;
    timer.pause();
    if (isLast) {
      commit();
      await finish(winnerOf2());
    } else {
      round++;
      shown = 1;
      answerShown = false;
      timer.configure(60000);
      commit();
    }
  }

  int? winnerOf2() {
    if (pts[0] == pts[1]) return null;
    return pts[0] > pts[1] ? 0 : 1;
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }
}

class HiddenGame extends StatelessWidget {
  final SessionService session;
  final int index;
  const HiddenGame({super.key, required this.session, required this.index});

  @override
  Widget build(BuildContext context) {
    return GameLoader<HiddenController>(
      create: () => HiddenController.load(session, index),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => _Body(c: c),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final HiddenController c;
  const _Body({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final q = c.qs[c.round];
    final clues = q.listOf('clues');

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 8, children: [
          StatusChip(label: 'الجولة ${c.round + 1} من ${c.qs.length}', color: t.primary, icon: Icons.flag),
          StatusChip(label: 'التلميح ${c.shown} من 5', color: t.gold, icon: Icons.lightbulb),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < c.shown && i < clues.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Panel(
              border: i == c.shown - 1 ? t.gold : null,
              child: Row(children: [
                CircleAvatar(
                    radius: 16,
                    backgroundColor: t.primary,
                    child: Text('${i + 1}',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onPrimary,
                            fontWeight: FontWeight.w900))),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(clues[i],
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(spacing: 10, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: c.shown < 5 ? c.nextHint : null,
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('التلميح التالي'),
          ),
          OutlinedButton.icon(
            onPressed: c.toggleAnswer,
            icon: Icon(c.answerShown ? Icons.visibility_off : Icons.visibility),
            label: Text(c.answerShown ? 'إخفاء الإجابة' : 'إظهار الإجابة'),
          ),
        ]),
        if (c.answerShown)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Panel(
              border: t.correct,
              child: Column(children: [
                Text(q.answer ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                if (q.answerMediaId != null) MediaView(mediaId: q.answerMediaId),
              ]),
            ),
          ),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreBar(names: c.teams, scores: c.pts),
        const SizedBox(height: 8),
        TimerPanel(controller: c.timer, label: 'وقت الجولة'),
        const SizedBox(height: 8),
        Panel(
          child: Text(
              'لو اتجاوب دلوقتي: ${hiddenPoints(c.shown)} نقطة (التلميح ${c.shown})',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: c.finished
              ? null
              : () async {
                  final r = await pickTeamDialog(context, c.teams,
                      title: 'مين جاوب؟', extraLabel: 'محدش جاوب');
                  if (r != null) await c.award(r);
                },
          icon: const Icon(Icons.navigate_before),
          label: Text(c.isLast ? 'إنهاء اللعبة' : 'الجولة التالية'),
        ),
      ],
    );
    return TwoPane(main: main, side: side);
  }
}
