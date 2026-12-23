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

const Map<String, int> kTileSeconds = {'sama': 60, 'hams': 30, 'tayra': 30};
const Map<String, String> kTileTitles = {
  'sama': 'عالصامت',
  'hams': 'همسة عتاب',
  'tayra': 'وهي طايرة',
  'damanti': 'علي ضمانتي',
};

/// لعبة البلاطات: عالصامت/همسة عتاب/وهي طايرة (10 بلاطات، بنك مشترك، مؤقت واحد)
/// وعلي ضمانتي (5 بلاطات، بنك مستقل، بدون مؤقت).
class TilesController extends GameController {
  TilesController(SessionService s, int i, this.mode) : super(s, i) {
    final secs = kTileSeconds[mode];
    timer = secs == null ? null : TimerController(secs * 1000, onPersist: _persist);
  }

  final String mode;
  TimerController? timer;
  List<BankItem> items = [];
  List<bool> used = [];
  List<int> pts = [0, 0];

  bool get hasTimer => timer != null;
  String get bank => mode == 'damanti' ? 'damanti' : 'shared';

  @override
  List<int> get scores => pts;

  void _persist() => session.saveGameState(index, encode(), scores);

  static Future<TilesController> load(SessionService s, int idx, String mode) async {
    final c = TilesController(s, idx, mode);
    final saved = s.s.gameStates['$idx'];
    if (saved != null && saved.isNotEmpty) {
      c.restore(saved);
    } else {
      final need = mode == 'damanti'
          ? {'easy': 2, 'medium': 2, 'hard': 1}
          : {'easy': 4, 'medium': 3, 'hard': 3};
      final drawn = await BankRepo.drawByLevels(c.bank, need);
      c.items = shuffled(drawn); // ترتيب المحتوى على البلاطات عشوائي
      c.used = List<bool>.filled(c.items.length, false);
      await c.registerDraw(c.bank, c.items.map((e) => e.id).toList());
    }
    return c;
  }

  @override
  Map<String, dynamic> encode() => {
        'mode': mode,
        'items': items.map((e) => e.toJson()).toList(),
        'used': used,
        'pts': pts,
        'timer': timer?.toJson(),
        'finished': finished,
      };

  void restore(Map<String, dynamic> j) {
    items = (j['items'] as List)
        .map((e) => BankItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    used = (j['used'] as List).map((e) => e == true).toList();
    pts = (j['pts'] as List).map((e) => e as int).toList();
    if (j['timer'] != null) timer?.restore(Map<String, dynamic>.from(j['timer'] as Map));
    finished = j['finished'] == true;
  }

  void markUsed(int i) {
    used[i] = true;
    commit();
  }

  void adjust(int team, int delta) {
    pts[team] += delta;
    commit();
  }

  @override
  void dispose() {
    timer?.dispose();
    super.dispose();
  }
}

class TilesGame extends StatefulWidget {
  final SessionService session;
  final int index;
  const TilesGame({super.key, required this.session, required this.index});

  @override
  State<TilesGame> createState() => _TilesGameState();
}

class _TilesGameState extends State<TilesGame> {
  /// اللعبة بتتحدد من اختيار الألعاب (عالصامت / همسة عتاب / وهي طايرة / علي ضمانتي)،
  /// فمفيش اختيار تاني جوه.
  late final String mode = widget.session.s.games[widget.index];

  @override
  Widget build(BuildContext context) {
    return GameLoader<TilesController>(
      create: () => TilesController.load(widget.session, widget.index, mode),
      builder: (context, c) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => _TilesBody(c: c),
      ),
    );
  }
}

class _TilesBody extends StatelessWidget {
  final TilesController c;
  const _TilesBody({required this.c});

  Future<void> _open(BuildContext context, int i) async {
    final it = c.items[i];
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.topStart,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                    label: const Text('إغلاق'),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (it.text.isNotEmpty)
                          Text(it.text,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 52, fontWeight: FontWeight.w900)),
                        if (c.mode == 'tayra' && it.listOf('rules').length == 3) ...[
                          const SizedBox(height: 8),
                          Text('قواعد',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: Theme.of(ctx).colorScheme.primary)),
                          for (final r in it.listOf('rules'))
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text('• $r',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                            ),
                        ],
                        if (it.mediaId != null) ...[
                          const SizedBox(height: 10),
                          MediaView(mediaId: it.mediaId, height: 340),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    c.markUsed(i); // يتلوّن كـ"مستخدم" بعد الإغلاق، وفضل قابل للفتح تاني
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final title = kTileTitles[c.mode]!;
    final main = LayoutBuilder(builder: (context, box) {
      final cols = columnsFor(box.maxWidth, 110, maxCols: 5);
      return GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: cols,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.35,
        children: [
          for (var i = 0; i < c.items.length; i++)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.used[i] ? t.neutral : t.primary,
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => _open(context, i),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('${i + 1}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                  if (c.used[i]) const Icon(Icons.check, size: 18),
                ],
              ),
            ),
        ],
      );
    });

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
        const SizedBox(height: 8),
        if (c.timer != null) ...[
          TimerPanel(controller: c.timer!),
          const SizedBox(height: 8),
        ],
        const Text('نقاط الفرق (يدوي)', style: TextStyle(fontWeight: FontWeight.w800)),
        ScorePanel(names: c.teams, scores: c.pts, onAdjust: c.adjust),
        const SizedBox(height: 10),
        FinishGameButton(c: c),
      ],
    );
    return TwoPane(main: main, side: side, mainFlex: 3, sideFlex: 2);
  }
}
