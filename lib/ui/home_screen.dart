import 'package:flutter/material.dart';

import '../session/session_service.dart';
import 'content_screens.dart';
import 'session_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';
import 'setup_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SessionService? active;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final a = await SessionService.loadActive();
    if (!mounted) return;
    setState(() {
      active = a;
      loading = false;
    });
  }

  Future<void> _go(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    _refresh();
  }

  Future<void> _newSession() async {
    if (active != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('فيه جلسة لسه شغالة'),
          content: const Text(
              'تكمّل الجلسة اللي قبل كده، ولا تنهيها وتفرش الحصيرة من جديد؟\n(إنهاؤها يمسح فقط محتوى الألعاب اللي اتلعبت فيها فعلاً.)'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
            OutlinedButton(onPressed: () => Navigator.pop(c, 'new'), child: const Text('إنهاء وبدء جديدة')),
            FilledButton(onPressed: () => Navigator.pop(c, 'resume'), child: const Text('كمل القعدة')),
          ],
        ),
      );
      if (choice == null) return;
      if (choice == 'resume') {
        await _go(SessionScreen(service: active!));
        return;
      }
      await active!.endEarly();
    }
    await _go(const SetupScreen());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(toolbarHeight: 36, actions: const [ThemeToggleButton()]),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: Image.asset('assets/logo.png', height: 200),
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (active != null) ...[
                          FilledButton.icon(
                            onPressed: () => _go(SessionScreen(service: active!)),
                            icon: const Icon(Icons.play_circle),
                            label: const Text('كمل القعدة'),
                          ),
                          const SizedBox(height: 10),
                        ],
                        FilledButton.icon(
                          onPressed: _newSession,
                          icon: const Icon(Icons.add_circle),
                          label: const Text('افرش الحصيرة'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _go(const BanksScreen()),
                          icon: const Icon(Icons.edit_note),
                          label: const Text('إدارة المحتوى'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => _go(const SettingsScreen()),
                          icon: const Icon(Icons.settings),
                          label: const Text('الإعدادات والمؤثرات الصوتية'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
