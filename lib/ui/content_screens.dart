import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../core/util.dart';
import '../data/bank_io.dart';
import '../data/bank_repo.dart';
import '../data/media_store.dart';
import '../data/models.dart';
import 'haara_manage_screen.dart';
import '../platform/platform.dart';
import 'widgets.dart';

/// قائمة البنوك (كل لعبة لها بنك مستقل ما عدا الثلاث ألعاب المشتركة).
class BanksScreen extends StatefulWidget {
  const BanksScreen({super.key});
  @override
  State<BanksScreen> createState() => _BanksScreenState();
}

class _BanksScreenState extends State<BanksScreen> {
  Future<Map<String, int>> _counts() async {
    final m = <String, int>{};
    for (final k in kBankOrder) {
      m[k] = await BankRepo.count(k);
    }
    return m;
  }

  late Future<Map<String, int>> _f = _counts();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة المحتوى'), actions: const [ThemeToggleButton()]),
      body: FutureBuilder<Map<String, int>>(
        future: _f,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final counts = snap.data!;
          return LayoutBuilder(builder: (context, box) {
            final cols = columnsFor(box.maxWidth, 340, maxCols: 3);
            const gap = 10.0;
            final w = (box.maxWidth - 24 - gap * (cols - 1)) / cols;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: gap, runSpacing: gap, children: [
                for (final k in kBankOrder)
                  SizedBox(
                    width: w,
                    child: Panel(
                      child: ListTile(
                        title: Text(kBankSpecs[k]!.title,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                        subtitle: Text('${counts[k]} عنصر'),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => k == 'haara'
                                  ? const HaaraManageScreen()
                                  : BankScreen(spec: kBankSpecs[k]!)));
                          setState(() => _f = _counts());
                        },
                      ),
                    ),
                  ),
              ]),
            );
          });
        },
      ),
    );
  }
}

/// تصدير بنك كـ ZIP ومشاركته.
Future<void> runBankExport(BuildContext context, BankSpec spec) async {
    try {
      final r = await BankIO.export(spec.key);
      if (r.warnings.isNotEmpty && context.mounted) {
        await infoDialog(context, 'تحذيرات التصدير', r.warnings.join('\n'));
      }
      await deliverZip(r.fileName, r.bytes, 'بنك ${spec.title}');
    } catch (e) {
      if (context.mounted) await infoDialog(context, 'فشل التصدير', '$e');
    }
}

/// استيراد ZIP داخل بنك. بترجّع true لو اتنفّذ استيراد.
Future<bool> runBankImport(BuildContext context, BankSpec spec) async {
    final pick = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: const ['zip'], withData: kIsWebPlatform);
    final picked = pick?.files.single;
    if (picked == null || !context.mounted) return false;
    ParsedArchive pa;
    try {
      pa = await BankIO.parse(await pickedBytes(picked));
    } on FormatException catch (e) {
      if (context.mounted) await infoDialog(context, 'ملف غير صالح', e.message);
      return false;
    }
    if (!context.mounted) return false;
    if (pa.bank != spec.key) {
      await infoDialog(
          context,
          'الأرشيف تبع بنك مختلف',
          'الملف ده تبع بنك "${kBankSpecs[pa.bank]?.title ?? pa.bank}" '
              'وإنت داخل بنك "${spec.title}". مش هيتم الاستيراد عشان بنك لعبة ما يتكتبش فوق بنك تاني.');
      return false;
    }
    final mode = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('استيراد في بنك ${spec.title}'),
        content: Text('الأرشيف فيه ${pa.items.length} عنصر.\n\n'
            '• دمج: يضيف العناصر الجديدة ويحتفظ بالموجود.\n'
            '• استبدال: يمسح محتوى البنك ده بس ويحط محتوى الأرشيف.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          OutlinedButton(onPressed: () => Navigator.pop(c, 'replace'), child: const Text('استبدال')),
          FilledButton(onPressed: () => Navigator.pop(c, 'merge'), child: const Text('دمج')),
        ],
      ),
    );
    if (mode == null || !context.mounted) return false;
    if (mode == 'replace') {
      final ok = await confirmDialog(
          context, 'هيتمسح كل محتوى "${spec.title}" الحالي ويتبدل بمحتوى الأرشيف. متأكد؟',
          ok: 'استبدال');
      if (!ok) return false;
    }
    final rep = await BankIO.run(spec.key, pa, replace: mode == 'replace');
    if (!context.mounted) return false;
    final sb = StringBuffer()
      ..writeln('تمت إضافة: ${rep.added}')
      ..writeln('متجاهَل (موجود بالفعل): ${rep.skippedExisting}')
      ..writeln('أخطاء: ${rep.errors.length}');
    if (rep.errors.isNotEmpty) sb.writeln('\n${rep.errors.take(30).join('\n')}');
    await infoDialog(context, 'نتيجة الاستيراد', sb.toString());
    return true;
}


class BankScreen extends StatefulWidget {
  final BankSpec spec;
  const BankScreen({super.key, required this.spec});
  @override
  State<BankScreen> createState() => _BankScreenState();
}

class _BankScreenState extends State<BankScreen> {
  List<BankItem> items = [];
  bool loading = true;
  String? filterCat;

  BankSpec get spec => widget.spec;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await BankRepo.items(spec.key);
    if (!mounted) return;
    setState(() {
      items = r;
      loading = false;
    });
  }

  Future<void> _edit([BankItem? item]) async {
    final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => ItemEditor(spec: spec, item: item)));
    if (ok == true) _load();
  }

  Future<void> _delete(BankItem it) async {
    if (await confirmDialog(context, 'تحذف العنصر ده نهائياً؟', ok: 'حذف')) {
      await BankRepo.delete(it);
      _load();
    }
  }

  Future<void> _export() => runBankExport(context, spec);

  Future<void> _import() async {
    if (await runBankImport(context, spec)) _load();
  }

  String _title(BankItem it) {
    if (it.text.isNotEmpty) return it.text;
    return it.answer ?? '(بدون نص)';
  }

  @override
  Widget build(BuildContext context) {
    final cats = <String>{for (final i in items) if (i.category != null) i.category!}.toList()..sort();
    final shown = filterCat == null ? items : items.where((i) => i.category == filterCat).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(spec.title, overflow: TextOverflow.ellipsis),
        actions: [
          const ThemeToggleButton(),
          IconButton(onPressed: _import, icon: const Icon(Icons.file_download), tooltip: 'استيراد ZIP'),
          IconButton(onPressed: _export, icon: const Icon(Icons.file_upload), tooltip: 'تصدير ZIP'),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('إضافة'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (spec.hasCategory && cats.isNotEmpty)
                  SizedBox(
                    height: 56,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.all(8),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                              label: const Text('الكل'),
                              selected: filterCat == null,
                              onSelected: (_) => setState(() => filterCat = null)),
                        ),
                        for (final c in cats)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                                label: Text(c),
                                selected: filterCat == c,
                                onSelected: (_) => setState(() => filterCat = c)),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: shown.isEmpty
                      ? const EmptyNote('مفيش عناصر لسه. اضغط "إضافة" أو استورد ملف ZIP.')
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 90, left: 8, right: 8),
                          itemCount: shown.length,
                          itemBuilder: (context, i) {
                            final it = shown[i];
                            final tags = <String>[
                              if (it.category != null) it.category!,
                              if (it.level != null) spec.levelLabel(it.level),
                              if (it.mediaId != null || it.answerMediaId != null) 'وسائط',
                            ];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Panel(
                                padding: EdgeInsets.zero,
                                child: ListTile(
                                  title: Text(_title(it),
                                      maxLines: 2, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(tags.join(' • ')),
                                  onTap: () => _edit(it),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => _delete(it),
                                    tooltip: 'حذف',
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

// ═════════════════════════ محرّر العنصر ═════════════════════════

class ItemEditor extends StatefulWidget {
  final BankSpec spec;
  final BankItem? item;

  /// لو متحدد: التصنيف (الفقرة) ثابت وما بيتعدلش من هنا (حارة المثقفين).
  final String? fixedCategory;
  final String? initialLevel;

  /// فقرة تمثيل: الإجابة اختيارية.
  final bool answerOptional;
  const ItemEditor({
    super.key,
    required this.spec,
    this.item,
    this.fixedCategory,
    this.initialLevel,
    this.answerOptional = false,
  });
  @override
  State<ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<ItemEditor> {
  late final TextEditingController category;
  late final TextEditingController text;
  late final TextEditingController answer;
  late final TextEditingController extraText;
  final List<TextEditingController> listCtrls = [];
  bool rulesOn = false;
  final List<TextEditingController> ruleCtrls = [];
  String? level;
  String? mediaId;
  String? answerMediaId;
  final Set<String> created = {};
  final Set<String> toDelete = {};
  bool saved = false;
  String? error;

  BankSpec get spec => widget.spec;

  @override
  void initState() {
    super.initState();
    final it = widget.item;
    category = TextEditingController(text: it?.category ?? widget.fixedCategory ?? '');
    text = TextEditingController(text: it?.text ?? '');
    answer = TextEditingController(text: it?.answer ?? '');
    extraText = TextEditingController(
        text: spec.extraTextKey == null ? '' : (it?.extraText(spec.extraTextKey!) ?? ''));
    level = it?.level ?? widget.initialLevel;
    mediaId = it?.mediaId;
    answerMediaId = it?.answerMediaId;
    final oldRules = it?.listOf('rules') ?? <String>[];
    rulesOn = oldRules.isNotEmpty;
    for (var i = 0; i < 3; i++) {
      ruleCtrls.add(TextEditingController(text: i < oldRules.length ? oldRules[i] : ''));
    }
    if (spec.listKey != null) {
      final existing = it?.listOf(spec.listKey!) ?? <String>[];
      final n = spec.listFixed ? spec.listMax : (existing.isEmpty ? 3 : existing.length);
      for (var i = 0; i < n; i++) {
        listCtrls.add(TextEditingController(text: i < existing.length ? existing[i] : ''));
      }
    }
  }

  @override
  void dispose() {
    if (!saved) {
      // وسائط اترفعت أثناء التحرير ولم يتم الحفظ: نمسحها عشان ما تبقاش يتيمة.
      for (final id in created) {
        MediaStore.delete(id);
      }
    }
    category.dispose();
    text.dispose();
    answer.dispose();
    extraText.dispose();
    for (final c in listCtrls) {
      c.dispose();
    }
    for (final c in ruleCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _pickMedia(List<String> types) async {
    FilePickerResult? r;
    if (types.length == 1 && types.first == 'image') {
      r = await FilePicker.platform.pickFiles(type: FileType.image, withData: kIsWebPlatform);
    } else {
      const exts = {
        'image': ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'],
        'audio': ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac'],
        'video': ['mp4', 'm4v', 'mov', 'webm', '3gp', 'mkv'],
      };
      r = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [for (final t in types) ...exts[t]!],
        withData: kIsWebPlatform,
      );
    }
    final file = r?.files.single;
    if (file == null) return null;
    final fname = file.name;
    final ext = fname.contains('.') ? fname.substring(fname.lastIndexOf('.')) : '';
    final type = MediaStore.typeForExtension(ext);
    if (!types.contains(type)) {
      if (mounted) {
        await infoDialog(context, 'نوع ملف غير مسموح', 'المسموح هنا: ${types.join('، ')}');
      }
      return null;
    }
    final a = await MediaStore.importBytes(await pickedBytes(file), type, ext, name: fname);
    created.add(a.id);
    return a.id;
  }

  void _drop(String? id) {
    if (id == null) return;
    if (created.remove(id)) {
      MediaStore.delete(id);
    } else {
      toDelete.add(id); // وسيط قديم: يتمسح فقط عند الحفظ
    }
  }

  Future<void> _save() async {
    final it = BankItem(
      id: widget.item?.id ?? newId(),
      bank: spec.key,
      category: spec.hasCategory ? category.text.trim() : null,
      level: spec.levels.isNotEmpty ? level : null,
      text: spec.textLabel != null ? text.text.trim() : '',
      answer: spec.answerLabel != null ? answer.text.trim() : null,
      extra: {
        if (spec.extraTextKey != null) spec.extraTextKey!: extraText.text.trim(),
        if (spec.listKey != null) spec.listKey!: listCtrls.map((c) => c.text.trim()).toList(),
        if (spec.hasRules && rulesOn) 'rules': ruleCtrls.map((c) => c.text.trim()).toList(),
      },
      mediaId: spec.mediaTypes.isEmpty ? null : mediaId,
      answerMediaId: spec.answerMediaTypes.isEmpty ? null : answerMediaId,
      createdAt: widget.item?.createdAt,
    );
    var err = spec.validate(it);
    if (widget.answerOptional && err == '${spec.answerLabel} مطلوب') err = null;
    if (err != null) {
      setState(() => error = err);
      return;
    }
    await BankRepo.save(it);
    for (final id in toDelete) {
      await MediaStore.delete(id);
    }
    saved = true;
    if (mounted) Navigator.pop(context, true);
  }

  Widget _mediaRow(String label, String? id, List<String> types, void Function(String?) set) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          if (id != null) MediaView(mediaId: id, height: 160),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () async {
                final nid = await _pickMedia(types);
                if (nid != null) {
                  _drop(id);
                  setState(() => set(nid));
                }
              },
              icon: const Icon(Icons.attach_file),
              label: Text(id == null ? 'إضافة ملف' : 'استبدال الملف'),
            ),
            if (id != null)
              TextButton.icon(
                onPressed: () {
                  _drop(id);
                  setState(() => set(null));
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('إزالة'),
              ),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    const gap = SizedBox(height: 10);
    return Scaffold(
      appBar: AppBar(title: Text(widget.item == null ? 'إضافة عنصر' : 'تعديل عنصر'), actions: const [ThemeToggleButton()]),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(spec.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          gap,
          if (spec.hasCategory && widget.fixedCategory == null) ...[
            TextField(
              controller: category,
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'التصنيف'),
            ),
            gap,
          ],
          if (spec.levels.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              value: level,
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'المستوى'),
              items: [
                for (final l in spec.levels) DropdownMenuItem(value: l.key, child: Text(l.label))
              ],
              onChanged: (v) => setState(() => level = v),
            ),
            gap,
          ],
          if (spec.textLabel != null) ...[
            TextField(
              controller: text,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(border: const OutlineInputBorder(), labelText: spec.textLabel),
            ),
            gap,
          ],
          if (spec.hasRules) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('قواعد (للعبة وهي طايرة)'),
              subtitle: const Text('3 نصوص بتظهر مصغّرة تحت الكلمة'),
              value: rulesOn,
              onChanged: (v) => setState(() => rulesOn = v),
            ),
            if (rulesOn)
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: TextField(
                    controller: ruleCtrls[i],
                    decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        isDense: true,
                        labelText: 'قاعدة ${i + 1}'),
                  ),
                ),
            gap,
          ],
          if (spec.mediaTypes.isNotEmpty) ...[
            _mediaRow('وسائط (${spec.mediaTypes.join('/')}) - اختياري', mediaId, spec.mediaTypes,
                (v) => mediaId = v),
            gap,
          ],
          if (spec.answerLabel != null) ...[
            TextField(
              controller: answer,
              decoration:
                  InputDecoration(border: const OutlineInputBorder(), labelText: spec.answerLabel),
            ),
            gap,
          ],
          if (spec.extraTextKey != null) ...[
            TextField(
              controller: extraText,
              decoration: InputDecoration(
                  border: const OutlineInputBorder(), labelText: spec.extraTextLabel),
            ),
            gap,
          ],
          if (spec.answerMediaTypes.isNotEmpty) ...[
            _mediaRow('صورة الإجابة - اختياري', answerMediaId, spec.answerMediaTypes,
                (v) => answerMediaId = v),
            gap,
          ],
          if (spec.listKey != null) ...[
            Text(
                spec.listFixed
                    ? '${spec.listLabel} (${spec.listMax} بالظبط)'
                    : '${spec.listLabel} (من ${spec.listMin} إلى ${spec.listMax})',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            for (var i = 0; i < listCtrls.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: listCtrls[i],
                      decoration: InputDecoration(
                          border: const OutlineInputBorder(), labelText: '${i + 1}', isDense: true),
                    ),
                  ),
                  if (!spec.listFixed)
                    IconButton(
                      onPressed: listCtrls.length > spec.listMin
                          ? () => setState(() => listCtrls.removeAt(i).dispose())
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                ]),
              ),
            if (!spec.listFixed)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: listCtrls.length < spec.listMax
                      ? () => setState(() => listCtrls.add(TextEditingController()))
                      : null,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة إجابة'),
                ),
              ),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(error!, style: TextStyle(color: t.wrong, fontWeight: FontWeight.w800)),
            ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('حفظ'),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
