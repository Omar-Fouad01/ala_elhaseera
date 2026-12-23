import 'package:flutter/material.dart';

import '../core/util.dart';
import '../data/bank_repo.dart';
import '../session/session_service.dart';
import '../ui/content_screens.dart';
import '../ui/widgets.dart';

/// أساس كل لعبة: حالة قابلة للتخزين (encode) + حفظ تلقائي بعد كل تغيير + إنهاء آمن ضد التكرار.
abstract class GameController extends ChangeNotifier {
  GameController(this.session, this.index);

  final SessionService session;
  final int index;
  bool finished = false;

  List<String> get teams => session.teams;
  int get startTeam => session.s.startTeam[index];

  /// حالة اللعبة كاملة (تُحفظ في الجلسة).
  Map<String, dynamic> encode();

  /// نقاط اللعبة الداخلية للعرض فقط (منفصلة عن نقاط الجلسة).
  List<int> get scores;

  void commit() {
    notifyListeners();
    session.saveGameState(index, encode(), scores);
  }

  /// إنهاء اللعبة. winner = null عند التعادل.
  Future<void> finish(int? winner) async {
    if (finished) return;
    finished = true;
    notifyListeners();
    await session.completeGame(index, encode(), scores, winner);
  }

  /// سحب المحتوى وتسجيله في الاستخدام (مرة واحدة عند بدء اللعبة).
  Future<void> registerDraw(String bank, List<String> ids) {
    return session.registerDraw(index, bank, ids, encode(), scores);
  }
}

/// يحمّل/يستعيد متحكم اللعبة (قد يسحب محتوى من البنك) ويعرض رسالة واضحة لو المحتوى ناقص.
class GameLoader<T extends GameController> extends StatefulWidget {
  final Future<T> Function() create;
  final Widget Function(BuildContext context, T controller) builder;
  const GameLoader({super.key, required this.create, required this.builder});

  @override
  State<GameLoader<T>> createState() => _GameLoaderState<T>();
}

class _GameLoaderState<T extends GameController> extends State<GameLoader<T>> {
  late Future<T> _f;
  T? _ctrl;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<T> _load() async {
    final c = await widget.create();
    _ctrl = c;
    return c;
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          final e = snap.error;
          final msg = e is InsufficientContent ? e.message : 'حصل خطأ أثناء تجهيز اللعبة: $e';
          return Center(
            child: Panel(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.inventory_2_outlined, size: 48),
                  const SizedBox(height: 8),
                  Text('المحتوى غير كافٍ لبدء اللعبة',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 10, children: [
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const BanksScreen())),
                      icon: const Icon(Icons.edit_note),
                      label: const Text('إدارة المحتوى'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _f = _load()),
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ]),
                ],
              ),
            ),
          );
        }
        return widget.builder(context, snap.data as T);
      },
    );
  }
}

/// زر "إنهاء اللعبة" مع تأكيد، ويحدد الفائز من النقاط.
class FinishGameButton extends StatelessWidget {
  final GameController c;
  final String label;
  const FinishGameButton({super.key, required this.c, this.label = 'إنهاء اللعبة'});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: c.finished
          ? null
          : () async {
              final w = winnerOf(c.scores);
              final msg = w == null
                  ? 'النتيجة تعادل (${c.scores[0]} - ${c.scores[1]}). تنهي اللعبة؟'
                  : 'الفائز: ${c.teams[w]} (${c.scores[0]} - ${c.scores[1]}). تنهي اللعبة؟';
              if (await confirmDialog(context, msg, ok: 'إنهاء')) {
                await c.finish(w);
              }
            },
      icon: const Icon(Icons.flag),
      label: Text(label),
    );
  }
}
