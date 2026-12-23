import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../core/util.dart';
import '../session/session_service.dart';
import '../session/session_state.dart';
import 'session_screen.dart';
import 'widgets.dart';

/// اختيار 5 ألعاب من العشرة، الاختيار مفتوح بدون مجموعات.
/// ترتيب اللعب = ترتيب الاختيار.
class SelectGamesScreen extends StatefulWidget {
  final List<String> teams;
  final List<List<String>> players;
  const SelectGamesScreen({super.key, required this.teams, required this.players});
  @override
  State<SelectGamesScreen> createState() => _SelectGamesScreenState();
}

class _SelectGamesScreenState extends State<SelectGamesScreen> {
  final List<String> order = [];
  bool busy = false;

  void _tap(GameDef g) {
    setState(() {
      if (order.contains(g.key)) {
        order.remove(g.key);
      } else if (order.length < kGamesPerSession) {
        order.add(g.key);
      }
    });
  }

  Future<void> _start() async {
    setState(() => busy = true);
    try {
      final svc = await SessionService.create(
        teams: widget.teams,
        players: widget.players,
        games: List<String>.from(order),
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => SessionScreen(service: svc)),
        (r) => r.isFirst,
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final valid = validateSelection(order) == null;
    return Scaffold(
      appBar: AppBar(title: const Text('اختيار الألعاب الخمسة'), actions: const [ThemeToggleButton()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text('اختار $kGamesPerSession ألعاب  —  ${order.length}/$kGamesPerSession',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: order.length == kGamesPerSession ? t.correct : t.text)),
            const SizedBox(height: 8),
            LayoutBuilder(builder: (context, box) {
              final cols = columnsFor(box.maxWidth, 150, maxCols: 5);
              const gap = 8.0;
              final w = (box.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(spacing: gap, runSpacing: gap, children: [
                for (final g in kGames) SizedBox(width: w, height: w + 42, child: _card(g, t)),
              ]);
            }),
            const SizedBox(height: 10),
            Panel(
              border: valid ? t.correct : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ترتيب اللعب (بترتيب الاختيار)',
                      style: TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  if (order.isEmpty) const Text('لسه ما اخترتش حاجة'),
                  for (var i = 0; i < order.length; i++)
                    Text('${i + 1}. ${gameDef(order[i]).title}',
                        style: const TextStyle(fontSize: 17)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: (valid && !busy) ? _start : null,
              icon: const Icon(Icons.play_arrow),
              label: const Text('ابدأ عالحصيرة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(GameDef g, Tk t) {
    final idx = order.indexOf(g.key);
    final selected = idx >= 0;
    final full = !selected && order.length >= kGamesPerSession;
    return Opacity(
      opacity: full ? 0.4 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: full ? null : () => _tap(g),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: selected ? tint(t.gold, 0.30) : t.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? t.gold : tint(t.text, 0.25), width: selected ? 3.5 : 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(fit: StackFit.expand, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/games/${g.key}.jpg',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: tint(t.text, 0.1),
                        child: const Icon(Icons.sports_esports, size: 40),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: t.gold,
                        child: Text('${idx + 1}',
                            style: const TextStyle(
                                color: Colors.black, fontWeight: FontWeight.w900, fontSize: 15)),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 3),
              Text(g.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }
}
