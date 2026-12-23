import 'package:flutter/material.dart';

import '../core/tokens.dart';
import 'widgets.dart';
import 'select_games_screen.dart';

/// إدخال أسماء الفريقين ولاعبيهم مرة واحدة (تُستخدم في كل الألعاب).
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final team = [TextEditingController(), TextEditingController()];
  final players = [
    [TextEditingController(), TextEditingController()],
    [TextEditingController(), TextEditingController()],
  ];
  String? error;

  @override
  void dispose() {
    for (final c in team) {
      c.dispose();
    }
    for (final l in players) {
      for (final c in l) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _next() {
    final all = [
      ...team.map((c) => c.text.trim()),
      ...players.expand((l) => l.map((c) => c.text.trim())),
    ];
    if (all.any((e) => e.isEmpty)) {
      setState(() => error = 'لازم تدخل اسم الفريقين وأسماء اللاعبين الأربعة');
      return;
    }
    if (team[0].text.trim() == team[1].text.trim()) {
      setState(() => error = 'اسم الفريقين لازم يكونوا مختلفين');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SelectGamesScreen(
        teams: team.map((c) => c.text.trim()).toList(),
        players: players.map((l) => l.map((c) => c.text.trim()).toList()).toList(),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    return Scaffold(
      appBar: AppBar(title: const Text('افرش الحصيرة'), actions: const [ThemeToggleButton()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            LayoutBuilder(builder: (context, box) {
              final two = box.maxWidth >= 640;
              final w = two ? (box.maxWidth - 12) / 2 : box.maxWidth;
              return Wrap(spacing: 12, runSpacing: 12, children: [
                for (var i = 0; i < 2; i++)
                  SizedBox(
                    width: w,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: t.team(i), width: 2.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: team[i],
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                            decoration: InputDecoration(
                                border: const OutlineInputBorder(),
                                labelText: 'اسم الفريق ${i == 0 ? 'الأول' : 'التاني'}'),
                          ),
                          const SizedBox(height: 8),
                          for (var p = 0; p < 2; p++) ...[
                            TextField(
                              controller: players[i][p],
                              decoration: InputDecoration(
                                  border: const OutlineInputBorder(),
                                  labelText: 'اللاعب ${p + 1}'),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ),
                  ),
              ]);
            }),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(error!, style: TextStyle(color: t.wrong, fontWeight: FontWeight.w800)),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _next,
              icon: const Icon(Icons.arrow_back),
              label: const Text('التالي: اختيار الألعاب'),
            ),
          ],
        ),
      ),
    );
  }
}
