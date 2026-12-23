import 'package:flutter/material.dart';

import '../core/sound.dart';
import '../core/tokens.dart';
import '../core/util.dart';
import '../data/bank_repo.dart';
import '../data/models.dart';
import '../session/scoring.dart';
import '../session/session_service.dart';
import '../ui/layout.dart';
import '../ui/widgets.dart';
import 'game_base.dart';

/// الأسانسير: 3 أسئلة، كل سؤال 13 إجابة مرقمة. مفيش مؤقت ومفيش اختيار فريق بادئ.
class ElevatorController extends GameController {
  ElevatorController(SessionService s, int i) : super(s, i);

  List<BankItem> qs = [];
  int qi = 0;
  List<List<int>> assign = [];
  List<List<int>> adj = [];
  List<int> qWin = [-2, -2, -2]; // -2 مفتوح، -1 تعادل، 0/1 الفائز

  @override
  List<int> get scores {
    var a = 0, b = 0;
    for (final w in qWin) {
      if (w == 0) a++;
      if (w == 1) b++;
    }
    return [a, b];
  }

  static Future<ElevatorController> load(SessionService s, int idx) async {
    final c = ElevatorController(s, idx);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) {
      c.restore(saved);
    } else {
      c.qs = await BankRepo.drawRandom('elevator', 3);
      c.assign = List.generate(3, (_) => List<int>.filled(13, -1));
      c.adj = List.generate(3, (_) => [0, 0]);
      await c.registerDraw('elevator', c.qs.map((e) => e.id).toList());
    }
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'qs': qs.map((e) => e.toJson()).toList(),
        'qi': qi,
        'assign': assign,
        'adj': adj,
        'qWin': qWin,
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    List<int> ints(dynamic l) => (l as List).map((e) => e as int).toList();
    qs = (j['qs'] as List)
        .map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    qi = j['qi'] as int;
    assign = (j['assign'] as List).map(ints).toList();
    adj = (j['adj'] as List).map(ints).toList();
    qWin = ints(j['qWin']);
    finished = j['finished'] == true;
  }

  int qScore(int team, [int? q]) {
    final i = q ?? qi;
    return elevatorTeamScore(assign[i], team) + adj[i][team];
  }

  int get unused => assign[qi].where((e) => e < 0).length;
  bool get isLast => qi == qs.length - 1;

  void give(int answerIndex, int team) {
    if (assign[qi][answerIndex] >= 0) return;
    assign[qi][answerIndex] = team;
    Sound.play('correct');
    commit();
  }

  void adjust(int team, int delta) {
    adj[qi][team] += delta;
    commit();
  }

  /// إغلاق السؤال الحالي (بعد تحذير الإجابات غير المستخدمة) والانتقال/الإنهاء.
  Future<void> closeQuestion() async {
    final a = qScore(0);
    final b = qScore(1);
    qWin[qi] = a == b ? -1 : (a > b ? 0 : 1);
    if (isLast) {
      commit();
      await finish(winnerOf(scores));
    } else {
      qi++;
      commit();
    }
  }
}

class ElevatorGame extends StatelessWidget {
  final SessionService session;
  final int index;
  const ElevatorGame({super.key, required this.session, required this.index});

  @override
  Widget build(BuildContext context) {
    return GameLoader<ElevatorController>(
      create: () => ElevatorController.load(session, index),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => _Body(c: c),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final ElevatorController c;
  const _Body({required this.c});

  Future<void> _tap(BuildContext context, int i) async {
    final r = await pickTeamDialog(context, c.teams,
        title: 'الإجابة رقم ${i + 1} (${elevatorAnswerPoints(i + 1)} نقطة)',
        extraLabel: 'إلغاء',
        cancelLabel: 'إغلاق');
    if (r != null && r >= 0) c.give(i, r);
  }

  Future<void> _next(BuildContext context) async {
    if (c.unused > 0) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('فيه إجابات لسه ما اتستخدمتش'),
          content: Text('باقي ${c.unused} إجابة. تكمل السؤال الحالي ولا تنتقل بالنقاط الحالية؟'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('كمّل السؤال الحالي')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(c.isLast ? 'أنهي اللعبة بالنقاط الحالية' : 'انتقل للسؤال التالي')),
          ],
        ),
      );
      if (go != true) return;
    } else if (c.isLast) {
      final ok = await confirmDialog(context, 'تنهي اللعبة؟', ok: 'إنهاء');
      if (!ok) return;
    }
    await c.closeQuestion();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final q = c.qs[c.qi];
    final answers = q.listOf('answers');

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 8, children: [
          StatusChip(label: 'السؤال ${c.qi + 1} من ${c.qs.length}', color: t.primary, icon: Icons.flag),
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
          final cols = columnsFor(box.maxWidth, 200, maxCols: 3);
          const gap = 8.0;
          final w = (box.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < answers.length; i++) _answer(context, i, answers[i], w, t),
            ],
          );
        }),
      ],
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('نقاط السؤال الحالي', style: TextStyle(fontWeight: FontWeight.w800)),
        ScoreBar(names: c.teams, scores: [c.qScore(0), c.qScore(1)]),
        const SizedBox(height: 6),
        Panel(
          child: Text('الأسئلة المكسوبة: ${c.teams[0]} ${c.scores[0]} - ${c.teams[1]} ${c.scores[1]}',
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        const Text('تصحيح يدوي للنقاط', style: TextStyle(fontWeight: FontWeight.w800)),
        ScorePanel(
            names: c.teams,
            scores: [c.qScore(0), c.qScore(1)],
            onAdjust: c.adjust),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: c.finished ? null : () => _next(context),
          icon: Icon(c.isLast ? Icons.flag : Icons.arrow_back),
          label: Text(c.isLast ? 'إنهاء اللعبة' : 'السؤال التالي'),
        ),
      ],
    );
    return TwoPane(main: main, side: side);
  }

  Widget _answer(BuildContext context, int i, String text, double width, Tk t) {
    final owner = c.assign[c.qi][i];
    final used = owner >= 0;
    final pts = elevatorAnswerPoints(i + 1);
    final color = used ? t.team(owner) : t.primary;
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: used ? null : () => _tap(context, i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: used ? tint(color, 0.22) : t.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color, width: 2.5),
          ),
          child: Row(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: pts < 0 ? t.wrong : color,
              child: Text('${i + 1}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  Text(
                      used ? '${c.teams[owner]} (${pts > 0 ? '+' : ''}$pts)' : '${pts > 0 ? '+' : ''}$pts نقطة',
                      style: TextStyle(fontSize: 12, color: pts < 0 ? t.wrong : t.muted)),
                ],
              ),
            ),
            if (used) Icon(Icons.check_circle, color: color),
          ]),
        ),
      ),
    );
  }
}
