import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../platform/platform.dart';

/// رقم إصدار قاعدة البيانات. أي تعديل في الجداول = إضافة عنصر جديد في [kMigrations]
/// ورفع هذا الرقم. (العنصر رقم i يحوّل القاعدة من الإصدار i إلى i+1)
const int kDbVersion = 3;

const List<List<String>> kMigrations = [
  // الإصدار 1
  [
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE TABLE media_assets('
        'id TEXT PRIMARY KEY, type TEXT NOT NULL, path TEXT NOT NULL, '
        'name TEXT, created_at INTEGER NOT NULL)',
    'CREATE TABLE bank_items('
        'id TEXT PRIMARY KEY, bank TEXT NOT NULL, category TEXT, level TEXT, '
        'text TEXT NOT NULL, answer TEXT, extra TEXT NOT NULL, '
        'media_id TEXT, answer_media_id TEXT, created_at INTEGER NOT NULL)',
    'CREATE INDEX idx_bank_items_bank ON bank_items(bank)',
    'CREATE TABLE sound_effects('
        'event_key TEXT PRIMARY KEY, media_id TEXT, enabled INTEGER NOT NULL)',
    'CREATE TABLE sessions('
        'id TEXT PRIMARY KEY, status TEXT NOT NULL, state_json TEXT NOT NULL, '
        'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
    'CREATE TABLE content_usage('
        'session_id TEXT NOT NULL, game_index INTEGER NOT NULL, '
        'bank TEXT NOT NULL, item_id TEXT NOT NULL, '
        'PRIMARY KEY(session_id, game_index, item_id))',
  ],
  // الإصدار 2: صور الفقرات وتجميعها في فئات (حارة المثقفين)
  [
    'CREATE TABLE haara_sections('
        'name TEXT PRIMARY KEY, grp TEXT, media_id TEXT)',
  ],
  // الإصدار 3: فئات حارة المثقفين + أيقونة وفقرة تمثيل، والمستويات بالنقاط بدل الألوان
  [
    'CREATE TABLE haara_groups(name TEXT PRIMARY KEY, icon TEXT)',
    'ALTER TABLE haara_sections ADD COLUMN icon TEXT',
    'ALTER TABLE haara_sections ADD COLUMN acting INTEGER NOT NULL DEFAULT 0',
    "UPDATE bank_items SET level = '100' WHERE bank = 'haara' AND level = 'yellow'",
    "UPDATE bank_items SET level = '200' WHERE bank = 'haara' AND level = 'orange'",
    "UPDATE bank_items SET level = '300' WHERE bank = 'haara' AND level = 'red'",
  ],
];

Future<Database> openAppDb(DatabaseFactory factory, String path) {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: kDbVersion,
      onCreate: (db, version) async {
        for (var i = 0; i < version; i++) {
          for (final s in kMigrations[i]) {
            await db.execute(s);
          }
        }
      },
      onUpgrade: (db, oldV, newV) async {
        for (var i = oldV; i < newV; i++) {
          for (final s in kMigrations[i]) {
            await db.execute(s);
          }
        }
      },
    ),
  );
}

class AppDb {
  static late Database db;

  static Future<void> init() async {
    await platformInitDb();
    final dir = await databaseFactory.getDatabasesPath();
    db = await openAppDb(databaseFactory, p.join(dir, 'ala_el_haseera.db'));
  }

  static Future<String?> getSetting(String key) async {
    final r = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    if (r.isEmpty) return null;
    return r.first['value'] as String?;
  }

  static Future<void> setSetting(String key, String value) async {
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
