import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../core/util.dart';
import 'bank_repo.dart';
import 'db.dart';
import 'media_store.dart';
import 'models.dart';
import 'section_repo.dart';

const int kArchiveSchema = 1;

class ExportResult {
  final String fileName;
  final Uint8List bytes;
  final int itemCount;
  final List<String> warnings;
  ExportResult(this.fileName, this.bytes, this.itemCount, this.warnings);
}

class ParsedArchive {
  final Map<String, dynamic> manifest;
  final Archive archive;
  ParsedArchive(this.manifest, this.archive);

  String get bank => (manifest['bank'] ?? '').toString();
  List<dynamic> get items => (manifest['items'] as List?) ?? const [];
}

class ImportReport {
  int added = 0;
  int skippedExisting = 0;
  final List<String> errors = [];
  bool replaced = false;
}

/// تصدير/استيراد بنك واحد كملف ZIP فيه manifest.json + مجلد media.
class BankIO {
  static Future<ExportResult> export(String bank) async {
    final items = await BankRepo.items(bank);
    final archive = Archive();
    final warnings = <String>[];
    final usedFiles = <String>{};

    Future<Map<String, dynamic>?> packMedia(String? mediaId, String ownerLabel) async {
      if (mediaId == null) return null;
      final a = await MediaStore.get(mediaId);
      final bytes = a == null ? null : await MediaStore.bytes(a);
      if (a == null || bytes == null) {
        warnings.add('ملف الوسائط مفقود للعنصر: $ownerLabel');
        return null;
      }
      final zipName = 'media/${a.path}';
      if (usedFiles.add(zipName)) {
        archive.addFile(ArchiveFile(zipName, bytes.length, bytes));
      }
      return {'file': zipName, 'type': a.type, 'name': a.name};
    }

    final out = <Map<String, dynamic>>[];
    for (final it in items) {
      final label = it.text.isNotEmpty ? it.text : (it.answer ?? it.id);
      out.add({
        'id': it.id,
        'category': it.category,
        'level': it.level,
        'text': it.text,
        'answer': it.answer,
        'extra': it.extra,
        'media': await packMedia(it.mediaId, label),
        'answerMedia': await packMedia(it.answerMediaId, label),
      });
    }

    Map<String, dynamic>? haaraMeta;
    if (bank == 'haara') {
      final groups = await GroupRepo.all();
      final secs = await SectionRepo.allWithOrphans();
      haaraMeta = {
        'groups': [
          for (final g in groups) {'name': g.name, 'icon': g.icon}
        ],
        'sections': [
          for (final sec in secs.values)
            {
              'name': sec.name,
              'group': sec.group,
              'icon': sec.icon,
              'acting': sec.acting,
              'media': await packMedia(sec.mediaId, 'فقرة ${sec.name}'),
            }
        ],
      };
    }

    final manifest = {
      'app': 'ala-el-haseera',
      'schema': kArchiveSchema,
      'bank': bank,
      'exportedAt': DateTime.now().toIso8601String(),
      'items': out,
      if (haaraMeta != null) 'haaraMeta': haaraMeta,
    };
    final mBytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest));
    archive.addFile(ArchiveFile('manifest.json', mBytes.length, mBytes));

    final data = ZipEncoder().encode(archive);
    if (data == null) throw Exception('فشل إنشاء ملف ZIP');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return ExportResult('haseera_${bank}_$stamp.zip', Uint8List.fromList(data), items.length, warnings);
  }

  /// يقرأ الأرشيف ويتحقق من هيكله الأساسي فقط. يرمي FormatException برسالة واضحة.
  static Future<ParsedArchive> parse(Uint8List bytes) async {
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FormatException('الملف ده مش ZIP سليم');
    }
    ArchiveFile? mf;
    for (final f in archive.files) {
      if (f.isFile && f.name == 'manifest.json') mf = f;
    }
    if (mf == null) throw const FormatException('الأرشيف ما فيهوش manifest.json');
    Map<String, dynamic> manifest;
    try {
      final d = jsonDecode(utf8.decode(mf.content as List<int>));
      manifest = Map<String, dynamic>.from(d as Map);
    } catch (_) {
      throw const FormatException('ملف manifest.json تالف');
    }
    if (manifest['app'] != 'ala-el-haseera') {
      throw const FormatException('الأرشيف ده مش تبع تطبيق عالحصيرة');
    }
    if (manifest['schema'] != kArchiveSchema) {
      throw FormatException('إصدار الأرشيف (${manifest['schema']}) غير مدعوم');
    }
    if (manifest['bank'] is! String || manifest['items'] is! List) {
      throw const FormatException('بنية الأرشيف ناقصة');
    }
    return ParsedArchive(manifest, archive);
  }

  static ArchiveFile? _file(Archive a, String name) {
    for (final f in a.files) {
      if (f.isFile && f.name == name) return f;
    }
    return null;
  }

  /// استيراد داخل البنك [bank]. [replace]=true يمسح محتوى هذا البنك فقط (بعد تأكيد من الواجهة).
  static Future<ImportReport> run(String bank, ParsedArchive pa,
      {required bool replace}) async {
    final spec = kBankSpecs[bank]!;
    final report = ImportReport();
    if (pa.bank != bank) {
      report.errors.add('الأرشيف تبع بنك (${pa.bank}) مش البنك المحدد ($bank).');
      return report;
    }

    // 1) تحقق من كل العناصر قبل أي تغيير.
    final valid = <Map<String, dynamic>>[];
    var n = 0;
    for (final raw in pa.items) {
      n++;
      if (raw is! Map) {
        report.errors.add('سجل رقم $n: شكل غير صحيح');
        continue;
      }
      final m = Map<String, dynamic>.from(raw);
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty) {
        report.errors.add('سجل رقم $n: المعرّف مفقود');
        continue;
      }
      final item = BankItem(
        id: id,
        bank: bank,
        category: m['category'] as String?,
        level: bank == 'haara' ? legacyHaaraLevel(m['level'] as String?) : m['level'] as String?,
        text: (m['text'] ?? '').toString(),
        answer: m['answer'] as String?,
        extra: Map<String, dynamic>.from((m['extra'] as Map?) ?? {}),
      );
      final err = spec.validate(item);
      if (err != null) {
        report.errors.add('سجل رقم $n: $err');
        continue;
      }
      var ok = true;
      for (final k in ['media', 'answerMedia']) {
        final mm = m[k];
        if (mm == null) continue;
        if (mm is! Map || _file(pa.archive, (mm['file'] ?? '').toString()) == null) {
          report.errors.add('سجل رقم $n: ملف الوسائط مفقود في الأرشيف');
          ok = false;
        }
      }
      if (ok) valid.add(m);
    }

    if (replace && valid.isEmpty) {
      report.errors.add('مفيش أي عنصر سليم في الأرشيف، فمش هتم الاستبدال عشان البنك ما يتفضاش.');
      return report;
    }

    // 2) الكتابة داخل Transaction واحدة.
    final existingIds = <String>{};
    if (!replace) {
      for (final it in await BankRepo.items(bank)) {
        existingIds.add(it.id);
      }
    }
    await AppDb.db.transaction((txn) async {
      if (replace) {
        await BankRepo.clearBankIn(txn, bank);
        report.replaced = true;
      }
      for (final m in valid) {
        final id = m['id'].toString();
        if (!replace && existingIds.contains(id)) {
          report.skippedExisting++;
          continue;
        }
        Future<String?> unpack(dynamic mm) async {
          if (mm == null) return null;
          final f = _file(pa.archive, mm['file'].toString())!;
          final ext = p.extension(mm['file'].toString());
          final a = await MediaStore.importBytes(
              f.content as List<int>, (mm['type'] ?? 'image').toString(), ext,
              name: mm['name'] as String?, ex: txn);
          return a.id;
        }

        final item = BankItem(
          id: id,
          bank: bank,
          category: m['category'] as String?,
          level: bank == 'haara' ? legacyHaaraLevel(m['level'] as String?) : m['level'] as String?,
          text: (m['text'] ?? '').toString(),
          answer: m['answer'] as String?,
          extra: Map<String, dynamic>.from((m['extra'] as Map?) ?? {}),
          mediaId: await unpack(m['media']),
          answerMediaId: await unpack(m['answerMedia']),
        );
        await BankRepo.save(item, ex: txn);
        report.added++;
      }
    });
    if (bank == 'haara') await _importHaaraMeta(pa, replace: replace);
    return report;
  }

  /// فئات وفقرات حارة المثقفين (صور وأيقونات) من الأرشيف.
  static Future<void> _importHaaraMeta(ParsedArchive pa, {required bool replace}) async {
    final meta = pa.manifest['haaraMeta'];
    if (meta is! Map) return;
    if (replace) {
      for (final sec in (await SectionRepo.all()).values) {
        await MediaStore.delete(sec.mediaId);
      }
      await AppDb.db.delete('haara_sections');
      await AppDb.db.delete('haara_groups');
    }
    final haveGroups = {for (final g in await GroupRepo.all()) g.name};
    for (final g in (meta['groups'] as List? ?? const [])) {
      if (g is! Map) continue;
      final name = (g['name'] ?? '').toString();
      if (name.isEmpty || haveGroups.contains(name)) continue;
      await GroupRepo.save(name, g['icon'] as String?);
    }
    final haveSecs = await SectionRepo.all();
    for (final sec in (meta['sections'] as List? ?? const [])) {
      if (sec is! Map) continue;
      final name = (sec['name'] ?? '').toString();
      if (name.isEmpty || haveSecs.containsKey(name)) continue;
      String? mediaId;
      final mm = sec['media'];
      if (mm is Map) {
        final f = _file(pa.archive, (mm['file'] ?? '').toString());
        if (f != null) {
          final a = await MediaStore.importBytes(
              f.content as List<int>, (mm['type'] ?? 'image').toString(),
              p.extension(mm['file'].toString()),
              name: mm['name'] as String?);
          mediaId = a.id;
        }
      }
      await SectionRepo.save(Section(name,
          group: sec['group'] as String?,
          icon: sec['icon'] as String?,
          acting: sec['acting'] == true,
          mediaId: mediaId));
    }
  }

  static String newItemId() => newId();
}
