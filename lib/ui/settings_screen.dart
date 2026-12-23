import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../app.dart';
import '../core/sound.dart';
import '../data/db.dart';
import '../data/demo_data.dart';
import '../data/media_store.dart';
import '../platform/platform.dart';
import 'widgets.dart';

/// الإعدادات العامة: الثيم + المؤثرات الصوتية (اختيارية، مكان واحد لكل اللعبة).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, Map<String, Object?>> rows = {};
  Map<String, String> names = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await AppDb.db.query('sound_effects');
    final m = <String, Map<String, Object?>>{};
    final n = <String, String>{};
    for (final e in r) {
      final k = e['event_key'] as String;
      m[k] = e;
      final a = await MediaStore.get(e['media_id'] as String?);
      n[k] = a?.name ?? '';
    }
    if (!mounted) return;
    setState(() {
      rows = m;
      names = n;
    });
  }

  Future<void> _pick(String key) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio, withData: kIsWebPlatform);
    final file = r?.files.single;
    if (file == null) return;
    final fe = file.name.contains('.') ? file.name.substring(file.name.lastIndexOf('.')) : '.mp3';
    final a = await MediaStore.importBytes(await pickedBytes(file), 'audio', fe, name: file.name);
    final old = rows[key]?['media_id'] as String?;
    await AppDb.db.insert(
      'sound_effects',
      {'event_key': key, 'media_id': a.id, 'enabled': 1},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (old != null) await MediaStore.delete(old);
    await Sound.refresh();
    _load();
  }

  Future<void> _remove(String key) async {
    final old = rows[key]?['media_id'] as String?;
    await AppDb.db.delete('sound_effects', where: 'event_key = ?', whereArgs: [key]);
    if (old != null) await MediaStore.delete(old);
    await Sound.refresh();
    _load();
  }

  Future<void> _enable(String key, bool v) async {
    await AppDb.db.update('sound_effects', {'enabled': v ? 1 : 0},
        where: 'event_key = ?', whereArgs: [key]);
    await Sound.refresh();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات'), actions: const [ThemeToggleButton()]),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Panel(
            child: ListenableBuilder(
              listenable: themeController,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('المظهر', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  const SizedBox(height: 8),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(value: ThemeMode.system, label: Text('تلقائي'), icon: Icon(Icons.brightness_auto)),
                      ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode)),
                      ButtonSegment(value: ThemeMode.dark, label: Text('داكن'), icon: Icon(Icons.dark_mode)),
                    ],
                    selected: {themeController.mode},
                    onSelectionChanged: (s) => themeController.set(s.first),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('محتوى تجريبي',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                const Text('أسئلة بسيطة لتجربة كل لعبة. تقدر تمسحها بزر واحد (بتمسح التجريبي بس).'),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  FilledButton.icon(
                    onPressed: () async {
                      final n = await DemoData.insert();
                      if (context.mounted) {
                        await infoDialog(context, 'تم', 'اتضاف المحتوى التجريبي ($n عنصر).');
                      }
                    },
                    icon: const Icon(Icons.library_add),
                    label: const Text('إضافة محتوى تجريبي'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (await confirmDialog(context, 'تمسح المحتوى التجريبي بس؟', ok: 'مسح')) {
                        final n = await DemoData.remove();
                        if (context.mounted) {
                          await infoDialog(context, 'تم', 'اتمسح $n عنصر تجريبي.');
                        }
                      }
                    },
                    icon: const Icon(Icons.delete_sweep),
                    label: const Text('مسح المحتوى التجريبي'),
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text('المؤثرات الصوتية (اختيارية)',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 4),
          const Text('لو ما اخترتش ملف لحدث، التطبيق يشتغل عادي من غير صوت.'),
          const SizedBox(height: 8),
          for (final e in Sound.events.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text(rows.containsKey(e.key)
                              ? (names[e.key]!.isEmpty ? 'ملف مضاف' : names[e.key]!)
                              : 'غير محدد'),
                        ],
                      ),
                    ),
                    if (rows.containsKey(e.key))
                      Switch(
                        value: (rows[e.key]!['enabled'] as int?) == 1,
                        onChanged: (v) => _enable(e.key, v),
                      ),
                    if (rows.containsKey(e.key))
                      IconButton(
                        onPressed: () => Sound.play(e.key),
                        icon: const Icon(Icons.play_arrow),
                        tooltip: 'تجربة',
                      ),
                    IconButton(
                      onPressed: () => _pick(e.key),
                      icon: Icon(rows.containsKey(e.key) ? Icons.swap_horiz : Icons.add),
                      tooltip: rows.containsKey(e.key) ? 'استبدال' : 'إضافة',
                    ),
                    if (rows.containsKey(e.key))
                      IconButton(
                        onPressed: () => _remove(e.key),
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'حذف',
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
