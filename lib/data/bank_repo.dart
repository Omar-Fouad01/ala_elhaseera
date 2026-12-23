import 'package:sqflite/sqflite.dart';

import '../core/util.dart';
import 'db.dart';
import 'media_store.dart';
import 'models.dart';

class InsufficientContent implements Exception {
  final String message;
  InsufficientContent(this.message);
  @override
  String toString() => message;
}

class BankRepo {
  static Future<List<BankItem>> items(String bank,
      {String? category, String? level}) async {
    final where = StringBuffer('bank = ?');
    final args = <Object?>[bank];
    if (category != null) {
      where.write(' AND category = ?');
      args.add(category);
    }
    if (level != null) {
      where.write(' AND level = ?');
      args.add(level);
    }
    final r = await AppDb.db.query('bank_items',
        where: where.toString(), whereArgs: args, orderBy: 'created_at ASC');
    return r.map(BankItem.fromMap).toList();
  }

  static Future<int> count(String bank) async {
    final r = await AppDb.db
        .rawQuery('SELECT COUNT(*) AS c FROM bank_items WHERE bank = ?', [bank]);
    return (r.first['c'] as int?) ?? 0;
  }

  static Future<void> save(BankItem item, {DatabaseExecutor? ex}) async {
    await (ex ?? AppDb.db).insert('bank_items', item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> delete(BankItem item) async {
    await AppDb.db.transaction((txn) async {
      await txn.delete('bank_items', where: 'id = ?', whereArgs: [item.id]);
      await MediaStore.delete(item.mediaId, ex: txn);
      await MediaStore.delete(item.answerMediaId, ex: txn);
    });
  }

  static Future<void> clearBank(String bank) async {
    await AppDb.db.transaction((txn) async {
      await clearBankIn(txn, bank);
    });
  }

  static Future<void> clearBankIn(DatabaseExecutor txn, String bank) async {
    final rows = await txn.query('bank_items', where: 'bank = ?', whereArgs: [bank]);
    for (final m in rows) {
      final it = BankItem.fromMap(m);
      await MediaStore.delete(it.mediaId, ex: txn);
      await MediaStore.delete(it.answerMediaId, ex: txn);
    }
    await txn.delete('bank_items', where: 'bank = ?', whereArgs: [bank]);
  }

  static Future<List<String>> categories(String bank) async {
    final r = await AppDb.db.rawQuery(
        'SELECT DISTINCT category FROM bank_items WHERE bank = ? AND category IS NOT NULL ORDER BY category',
        [bank]);
    return r.map((e) => e['category'] as String).toList();
  }

  /// أعداد الأسئلة لكل تصنيف ولكل لون: {فقرة: {'100': n, '200': n, '300': n}}
  static Future<Map<String, Map<String, int>>> haaraCounts() async {
    final all = await items('haara');
    final out = <String, Map<String, int>>{};
    for (final it in all) {
      final c = it.category ?? '';
      out.putIfAbsent(c, () => {'100': 0, '200': 0, '300': 0});
      final l = it.level ?? '';
      if (out[c]!.containsKey(l)) out[c]![l] = out[c]![l]! + 1;
    }
    return out;
  }

  /// سحب عشوائي بدون تكرار.
  static Future<List<BankItem>> drawRandom(String bank, int n,
      {String? level, String? category}) async {
    final all = await items(bank, level: level, category: category);
    if (all.length < n) {
      throw InsufficientContent(
          'البنك مش فيه محتوى كفاية: محتاج $n عنصر والموجود ${all.length}.');
    }
    return shuffled(all).take(n).toList();
  }

  /// سحب بعدد معيّن لكل مستوى (مثلاً سهل 4 + متوسط 3 + صعب 3).
  static Future<List<BankItem>> drawByLevels(
      String bank, Map<String, int> need) async {
    final out = <BankItem>[];
    final labels = {'easy': 'سهل', 'medium': 'متوسط', 'hard': 'صعب'};
    for (final e in need.entries) {
      final all = await items(bank, level: e.key);
      if (all.length < e.value) {
        throw InsufficientContent(
            'محتاج ${e.value} عناصر مستوى (${labels[e.key] ?? e.key}) والموجود ${all.length}.');
      }
      out.addAll(shuffled(all).take(e.value));
    }
    return out;
  }
}
