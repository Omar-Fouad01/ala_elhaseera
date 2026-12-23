import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/tokens.dart';
import '../games/bomb.dart';
import '../games/elevator.dart';
import '../games/haara.dart';
import '../games/hidden.dart';
import '../games/intesh.dart';
import '../games/lehaf.dart';
import '../games/tiles.dart';
import '../session/session_service.dart';
import '../session/session_state.dart';
import 'timer.dart';
import 'widgets.dart';

/// شاشة الجلسة: اختيار الفريق البادئ → اللعبة → القرارات بين الألعاب (نكمل/اتحسمت/بلن) → النتيجة.
/// الاتجاه أفقي (Landscape) طوال اللعب.
class SessionScreen extends StatefulWidget {
  final SessionService service;
  const SessionScreen({super.key, required this.service});
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  SessionService get svc => widget.service;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  Widget _game() {
    final key = svc.s.games[svc.current];
    final idx = svc.current;
    final k = ValueKey('game-$idx-${svc.s.id}');
    switch (key) {
      case 'haara':
        return HaaraGame(key: k, session: svc, index: idx);
      case 'intesh':
        return IntheshGame(key: k, session: svc, index: idx);
      case 'sama':
      case 'hams':
      case 'tayra':
      case 'damanti':
        return TilesGame(key: k, session: svc, index: idx);
      case 'lehaf':
        return LehafGame(key: k, session: svc, index: idx);
      case 'hidden':
        return HiddenGame(key: k, session: svc, index: idx);
      case 'elevator':
        return ElevatorGame(key: k, session: svc, index: idx);
      default:
        return BombGame(key: k, session: svc, index: idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        final s = svc.s;
        final title = s.finished
            ? 'النتيجة النهائية'
            : '${svc.currentDef.title}  (${s.current + 1} من ${s.games.length})';
        Widget body;
        switch (s.phase) {
          case 'finished':
            body = _Final(svc: svc);
            break;
          case 'pick':
            body = _StartPick(svc: svc);
            break;
          case 'between':
            body = _Between(svc: svc);
            break;
          default:
            body = _game();
        }
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 36,
            title: Text(title),
            leading: IconButton(
              icon: const Icon(Icons.home),
              tooltip: 'الرئيسية',
              onPressed: () async {
                if (s.finished) {
                  Navigator.of(context).pop();
                  return;
                }
                final ok = await confirmDialog(
                    context, 'الجلسة محفوظة تلقائياً وتقدر تستكملها من الشاشة الرئيسية. تخرج؟',
                    ok: 'خروج');
                if (ok && context.mounted) Navigator.of(context).pop();
              },
            ), actions: const [ThemeToggleButton()]),
          body: SafeArea(
            child: Column(
              children: [
                _Strip(svc: svc),
                Expanded(child: body),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// شريط نقاط الجلسة (الفوز بالألعاب + بلن) ظاهر طوال الجلسة.
class _Strip extends StatelessWidget {
  final SessionService svc;
  const _Strip({required this.svc});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
      child: Row(children: [
        const Text('نقاط الجلسة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
        Expanded(child: ScoreBar(names: svc.teams, scores: svc.s.score)),
      ]),
    );
  }
}

class _StartPick extends StatelessWidget {
  final SessionService svc;
  const _StartPick({required this.svc});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('مين يبدأ في ${svc.currentDef.title}؟',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 10),
            Wrap(spacing: 16, runSpacing: 12, alignment: WrapAlignment.center, children: [
              for (var i = 0; i < 2; i++)
                SizedBox(
                  width: 260,
                  height: 90,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: t.team(i),
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                    onPressed: () => svc.chooseStart(i),
                    child: Text(svc.teamName(i), textAlign: TextAlign.center),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Between extends StatelessWidget {
  final SessionService svc;
  const _Between({required this.svc});

  Future<void> _blan(BuildContext context) async {
    final eligible = svc.blanEligible();
    if (eligible.isEmpty) return;
    final team = await showDialog<int>(
      context: context,
      builder: (c) {
        final t = c.tk;
        return AlertDialog(
          title: const Text('مين الفريق اللي هيستخدم بلن؟'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final i in eligible)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SizedBox(
                  width: 280,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: t.team(i)),
                    onPressed: () => Navigator.pop(c, i),
                    child: Text(svc.teamName(i)),
                  ),
                ),
              ),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء'))],
        );
      },
    );
    if (team != null) await svc.startBlan(team);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    if (svc.s.blan != null) return _BlanFlow(key: ValueKey(svc.s.blan!['team']), svc: svc);

    final i = svc.current;
    final def = svc.currentDef;
    final w = svc.s.gameWinner['$i'];
    final gs = svc.s.gameScores['$i'] ?? [0, 0];
    final eligible = svc.blanEligible();
    final showBlan = i < 3; // لا بلن بين اللعبة 4 و5

    String blanNote = '';
    if (showBlan && eligible.isEmpty) {
      blanNote = svc.blanStageTaken
          ? 'بلن اتستخدم في المرحلة دي، والفريق التاني ممكن يستخدمه في مرحلة جاية.'
          : 'الفريقين استخدموا بلن قبل كده.';
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                border: t.gold,
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Text('انتهت لعبة ${def.title}',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text('نقاط اللعبة: ${svc.teamName(0)} ${gs[0]} - ${svc.teamName(1)} ${gs[1]}',
                      style: const TextStyle(fontSize: 17)),
                  const SizedBox(height: 4),
                  Text(
                      w == null || w < 0
                          ? 'تعادل: نقطة جلسة لكل فريق'
                          : 'فاز: ${svc.teamName(w)} (+1 نقطة جلسة)',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: t.gold)),
                ]),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.center, children: [
                SizedBox(
                  width: 190,
                  child: FilledButton.icon(
                    onPressed: svc.proceed,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('نكمل'),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: t.secondary),
                    onPressed: () async {
                      final ok = await confirmDialog(context,
                          'تنهي عالحصيرة دلوقتي وتعرض النتيجة؟ الألعاب اللي ما اتلعبتش مش هيتمسح محتواها.',
                          ok: 'اتحسمت');
                      if (ok) await svc.endEarly();
                    },
                    icon: const Icon(Icons.flag),
                    label: const Text('اتحسمت'),
                  ),
                ),
                if (showBlan)
                  SizedBox(
                    width: 190,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: t.turquoise),
                      onPressed: eligible.isEmpty ? null : () => _blan(context),
                      icon: const Icon(Icons.help_center),
                      label: const Text('بلن'),
                    ),
                  ),
              ]),
              if (blanNote.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(blanNote, textAlign: TextAlign.center),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlanFlow extends StatefulWidget {
  final SessionService svc;
  const _BlanFlow({super.key, required this.svc});
  @override
  State<_BlanFlow> createState() => _BlanFlowState();
}

class _BlanFlowState extends State<_BlanFlow> {
  late final TimerController timer;

  @override
  void initState() {
    super.initState();
    timer = TimerController(45000,
        onPersist: () => widget.svc.saveBlanTimer(timer.toJson()));
    final saved = widget.svc.s.blan?['timer'];
    if (saved != null) timer.restore(Map<String, dynamic>.from(saved as Map));
  }

  @override
  void dispose() {
    timer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final svc = widget.svc;
    final team = svc.s.blan!['team'] as int;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                border: t.team(team),
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  Text('بلن — ${svc.teamName(team)}',
                      style: TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w900, color: t.team(team))),
                  const SizedBox(height: 4),
                  const Text('المقدّم يسأل سؤال من برا التطبيق (مش متخزن في أي بنك).'),
                ]),
              ),
              const SizedBox(height: 10),
              TimerPanel(controller: timer, label: '45 ثانية'),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: t.correct),
                    onPressed: () => svc.recordBlan(true),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('صحيحة (+1 نقطة)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: t.wrong),
                    onPressed: () => svc.recordBlan(false),
                    icon: const Icon(Icons.cancel),
                    label: const Text('خاطئة'),
                  ),
                ),
              ]),
              ListenableBuilder(
                listenable: timer,
                builder: (context, _) => timer.started
                    ? const SizedBox.shrink()
                    : TextButton(
                        onPressed: svc.cancelBlan,
                        child: const Text('إلغاء (من غير استخدام بلن)')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Final extends StatelessWidget {
  final SessionService svc;
  const _Final({required this.svc});

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final s = svc.s;
    final w = s.score[0] == s.score[1] ? null : (s.score[0] > s.score[1] ? 0 : 1);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                border: t.gold,
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  if (w == null)
                    Text('تعادل',
                        style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: t.gold))
                  else ...[
                    Icon(Icons.emoji_events, size: 110, color: t.gold),
                    Text(svc.teamName(w),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: t.gold)),
                    const Text('Winner, winner, chicken dinner',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  ],
                  const SizedBox(height: 8),
                  Text('${svc.teamName(0)} ${s.score[0]}  —  ${svc.teamName(1)} ${s.score[1]}',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                  if (s.endedEarly)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('انتهت الجلسة بـ "اتحسمت"'),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < s.games.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '${i + 1}. ${gameDef(s.games[i]).title}: ' +
                              (s.status[i] != 'done'
                                  ? 'لم تُلعب'
                                  : (s.gameWinner['$i'] == null || s.gameWinner['$i']! < 0
                                      ? 'تعادل'
                                      : 'فاز ${svc.teamName(s.gameWinner['$i']!)}')),
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                    if (s.blanUsed[0] || s.blanUsed[1])
                      Text(
                          'بلن: ${[
                            if (s.blanUsed[0]) svc.teamName(0),
                            if (s.blanUsed[1]) svc.teamName(1)
                          ].join(' و ')} استخدموه',
                          style: const TextStyle(fontSize: 15)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.home),
                label: const Text('الرئيسية'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
