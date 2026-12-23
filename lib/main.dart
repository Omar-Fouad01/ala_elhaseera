import 'package:flutter/material.dart';

import 'app.dart';
import 'core/sound.dart';
import 'data/db.dart';
import 'data/media_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AppDb.init();
    await MediaStore.init();
    try {
      await Sound.refresh();
    } catch (_) {}
    await themeController.load();
  } catch (e, st) {
    // بدل الشاشة البيضاء: اعرض سبب فشل التشغيل (مهم على الويب لو sqlite3.wasm ناقص).
    runApp(_StartupError('$e\n\n$st'));
    return;
  }
  runApp(const HaseeraApp());
}

class _StartupError extends StatelessWidget {
  final String message;
  const _StartupError(this.message);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText('فشل تشغيل التطبيق:\n\n$message'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
