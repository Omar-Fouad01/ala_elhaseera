import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import 'bank_repo.dart';
import 'db.dart';
import 'media_store.dart';

/// فقرة في حارة المثقفين (مثلاً "أعلام"). اسمها هو نفس `category` في أسئلة بنك حارة المثقفين.
/// الفقرة تتبع فئة (مثلاً "جغرافيا") وليها صورة وأيقونة، وممكن تكون فقرة تمثيل
/// (المقدّم هو اللي بيحكم والإجابة اختيارية).
class Section {
  final String name;
  final String? group;
  final String? mediaId;
  final String? icon;
  final bool acting;
  const Section(this.name, {this.group, this.mediaId, this.icon, this.acting = false});

  Section copyWith({String? name, String? group, String? mediaId, String? icon, bool? acting}) =>
      Section(name ?? this.name,
          group: group ?? this.group,
          mediaId: mediaId ?? this.mediaId,
          icon: icon ?? this.icon,
          acting: acting ?? this.acting);
}

class GroupRec {
  final String name;
  final String? icon;
  const GroupRec(this.name, {this.icon});
}

Section _fromRow(Map<String, Object?> m) => Section(m['name'] as String,
    group: m['grp'] as String?,
    mediaId: m['media_id'] as String?,
    icon: m['icon'] as String?,
    acting: (m['acting'] as int? ?? 0) == 1);

class SectionRepo {
  /// الفقرات المسجّلة فقط.
  static Future<Map<String, Section>> all() async {
    final r = await AppDb.db.query('haara_sections');
    return {for (final m in r) m['name'] as String: _fromRow(m)};
  }

  /// كل الفقرات: المسجّلة + أي تصنيف عنده أسئلة بدون تسجيل (بدون فئة).
  static Future<Map<String, Section>> allWithOrphans() async {
    final out = await all();
    for (final c in await BankRepo.categories('haara')) {
      out.putIfAbsent(c, () => Section(c));
    }
    return out;
  }

  static Future<Section?> get(String name) async {
    final r = await AppDb.db.query('haara_sections', where: 'name = ?', whereArgs: [name]);
    return r.isEmpty ? null : _fromRow(r.first);
  }

  /// يحفظ فقرة جديدة أو معدّلة. [oldName] لو الاسم اتغيّر (بيتنقل معاه الأسئلة).
  static Future<void> save(Section s, {String? oldName}) async {
    final key = oldName ?? s.name;
    final old = await get(key);
    if (old?.mediaId != null && old!.mediaId != s.mediaId) {
      await MediaStore.delete(old.mediaId);
    }
    await AppDb.db.transaction((txn) async {
      if (oldName != null && oldName != s.name) {
        await txn.update('bank_items', {'category': s.name},
            where: "bank = 'haara' AND category = ?", whereArgs: [oldName]);
        await txn.delete('haara_sections', where: 'name = ?', whereArgs: [oldName]);
      }
      final g = (s.group ?? '').trim();
      await txn.insert(
          'haara_sections',
          {
            'name': s.name,
            'grp': g.isEmpty ? null : g,
            'media_id': s.mediaId,
            'icon': s.icon,
            'acting': s.acting ? 1 : 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      if (g.isNotEmpty) {
        await txn.insert('haara_groups', {'name': g},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  /// يحذف الفقرة وكل أسئلتها وصورتها.
  static Future<void> delete(String name) async {
    final sec = await get(name);
    for (final it in await BankRepo.items('haara', category: name)) {
      await BankRepo.delete(it);
    }
    await AppDb.db.delete('haara_sections', where: 'name = ?', whereArgs: [name]);
    await MediaStore.delete(sec?.mediaId);
  }
}

class GroupRepo {
  /// الفئات المسجّلة + أي فئة مذكورة في فقرة بدون تسجيل.
  static Future<List<GroupRec>> all() async {
    final r = await AppDb.db.query('haara_groups', orderBy: 'rowid ASC');
    final out = [for (final m in r) GroupRec(m['name'] as String, icon: m['icon'] as String?)];
    final names = out.map((e) => e.name).toSet();
    for (final s in (await SectionRepo.all()).values) {
      if (s.group != null && names.add(s.group!)) out.add(GroupRec(s.group!));
    }
    return out;
  }

  static Future<void> save(String name, String? icon, {String? oldName}) async {
    await AppDb.db.transaction((txn) async {
      if (oldName != null && oldName != name) {
        await txn.update('haara_sections', {'grp': name}, where: 'grp = ?', whereArgs: [oldName]);
        await txn.delete('haara_groups', where: 'name = ?', whereArgs: [oldName]);
      }
      await txn.insert('haara_groups', {'name': name, 'icon': icon},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// يحذف الفئة وكل فقراتها وأسئلتها.
  static Future<void> delete(String name) async {
    final secs = await SectionRepo.all();
    for (final s in secs.values.where((e) => e.group == name)) {
      await SectionRepo.delete(s.name);
    }
    await AppDb.db.delete('haara_groups', where: 'name = ?', whereArgs: [name]);
  }
}
