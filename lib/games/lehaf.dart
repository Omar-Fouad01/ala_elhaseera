import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../core/util.dart';
import '../data/bank_repo.dart';
import '../data/models.dart';
import '../session/session_service.dart';
import '../ui/layout.dart';
import '../ui/timer.dart';
import '../ui/widgets.dart';
import 'game_base.dart';

/// علي قد لحافك: 5 أسئلة، كل سؤال قائمة إجابات (حتى 50) والمقدّم يعلّم المقبول منها.
/// الأدوار بين الفريقين يديرها المقدّم (التطبيق لا يتحكم فيها).
class LehafController extends GameController {
  LehafController(SessionService s, int i) : super(s, i) {
    timer = TimerController(30000, onPersist: _persist);
  }

  late final TimerController timer;
  List<BankItem> qs = [];
  int qi = 0;
  List<Set<int>> checked = [];
  Map<int, Map<String, dynamic>> timerStates = {};
  List<int> pts = [0, 0];

  @override
  List<int> get scores => pts;

  void _persist() => session.saveGameState(index, encode(), scores);

  static Future<LehafController> load(SessionService s, int idx) async {
    final c = LehafController(s, idx);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) {
      c.restore(saved);
    } else {
      c.qs = await BankRepo.drawRandom('lehaf', 5);
      c.checked = List.generate(5, (_) => <int>{});
      await c.registerDraw('lehaf', c.qs.map((e) => e.id).toList());
    }
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'qs': qs.map((e) => e.toJson()).toList(),
        'qi': qi,
        'checked': checked.map((s) => s.toList()).toList(),
        'timerStates': timerStates.map((k, v) => MapEntry('$k', v)),
        'pts': pts,
        'timer': timer.toJson(),
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    qs = (j['qs'] as List)
        .map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    qi = j['qi'] as int;
    checked = (j['checked'] as List)
        .map((l) => (l as List).map((e) => e as int).toSet())
        .toList();
    timerStates = ((j['timerStates'] as Map?) ?? {}).map(
        (k, v) => MapEntry(int.parse(k.toString()), Map<String, dynamic>.from(v as Map)));
    pts = (j['pts'] as List).map((e) => e as int).toList();
    timer.restore(Map<String, dynamic>.from(j['timer'] as Map));
    finished = j['finished'] == true;
  }

  void toggle(int answerIndex) {
    final s = checked[qi];
    if (!s.remove(answerIndex)) s.add(answerIndex);
    commit();
  }

  void adjust(int team, int delta) {
    pts[team] += delta;
    commit();
  }

  void go(int newIndex) {
    if (newIndex < 0 || newIndex >= qs.length || newIndex == qi) return;
    timer.pause();
    timerStates[qi] = timer.toJson();
    qi = newIndex;
    final saved = timerStates[qi];
    if (saved != null) {
      timer.restore(saved);
    } else {
      timer.configure(30000);
    }
    commit();
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }
}

class LehafGame extends StatelessWidget {
  final SessionService session;
  final int index;
  const LehafGame({super.key, required this.session, required this.index});

  @override
  Widget build(BuildContext context) {
    return GameLoader<LehafController>(
      create: () => LehafController.load(session, index),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => _Body(c: c),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final LehafController c;
  const _Body({required this.c});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final q = c.qs[c.qi];
    final answers = q.listOf('answers');
    final isLast = c.qi == c.qs.length - 1;

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 8, children: [
          StatusChip(label: 'السؤال ${c.qi + 1} من ${c.qs.length}', color: t.primary, icon: Icons.flag),
          StatusChip(
              label: 'المحدد: ${c.checked[c.qi].length} من ${answers.length}',
              color: t.gold,
              icon: Icons.check_box),
        ]),
        const SizedBox(height: 8),
        Panel(
          padding: const EdgeInsets.all(8),
          child: Text(q.text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, height: 1.4)),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          final cols = columnsFor(box.maxWidth, 220, maxCols: 4);
          const gap = 8.0;
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < answers.length; i++)
                Builder(builder: (context) {
                  final col = kAnswerColors[i % kAnswerColors.length];
                  final on = c.checked[c.qi].contains(i);
                  final fg = on ? Tk.onColor(col) : t.text;
                  return SizedBox(
                    width: w,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => c.toggle(i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        decoration: BoxDecoration(
                          color: on ? col : tint(col, 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: col, width: 2),
                        ),
                        child: Row(children: [
                          Icon(on ? Icons.check_circle : Icons.circle_outlined, color: on ? fg : col),
                          const SizedBox(width: 6),
                          Expanded(
                              child: Text(answers[i],
                                  style: TextStyle(
                                      fontSize: 17, fontWeight: FontWeight.w800, color: fg))),
                        ]),
                      ),
                    ),
                  );
                }),
            ],
          );
        }),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TimerPanel(controller: c.timer, label: 'وقت السؤال'),
        const SizedBox(height: 8),
        const Text('نقاط الفرق (يدوي)', style: TextStyle(fontWeight: FontWeight.w800)),
        ScorePanel(names: c.teams, scores: c.pts, onAdjust: c.adjust),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: c.qi > 0 ? () => c.go(c.qi - 1) : null,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('السؤال السابق'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: !isLast ? () => c.go(c.qi + 1) : null,
              icon: const Icon(Icons.arrow_back),
              label: const Text('السؤال التالي'),
            ),
          ),
        ]),
        if (isLast) ...[
          const SizedBox(height: 10),
          FinishGameButton(c: c),
        ],
      ],
    );
    return TwoPane(main: main, side: side);
  }
}
