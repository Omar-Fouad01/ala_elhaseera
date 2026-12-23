import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../data/bank_repo.dart';
import '../data/media_store.dart';
import '../data/models.dart';
import '../data/section_repo.dart';
import 'category_icons.dart';
import 'content_screens.dart';
import 'sections_screen.dart';
import '../platform/platform.dart';
import 'widgets.dart';

const List<String> kHaaraLevels = ['100', '200', '300'];
const int kMinPerLevel = 2;

class _SecView {
  final Section sec;
  final List<BankItem> items;
  _SecView(this.sec, this.items);
  int countAt(String l) => items.where((i) => i.level == l).length;
  int get missing =>
      kHaaraLevels.fold(0, (s, l) => s + (kMinPerLevel - countAt(l)).clamp(0, kMinPerLevel));
  bool get playable => missing == 0;
}

/// إدارة بنك حارة المثقفين: الفئات وتحتها الفقرات، والدخول على أسئلة كل فقرة.
class HaaraManageScreen extends StatefulWidget {
  const HaaraManageScreen({super.key});
  @override
  State<HaaraManageScreen> createState() => _HaaraManageScreenState();
}

class _HaaraManageScreenState extends State<HaaraManageScreen> {
  List<GroupRec>? groups;
  Map<String, _SecView> secs = {};
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await GroupRepo.all();
      final s = await SectionRepo.allWithOrphans();
      final items = await BankRepo.items('haara');
      final byCat = <String, List<BankItem>>{};
      for (final it in items) {
        byCat.putIfAbsent(it.category ?? '', () => []).add(it);
      }
      if (!mounted) return;
      setState(() {
        groups = g;
        secs = {for (final e in s.entries) e.key: _SecView(e.value, byCat[e.key] ?? [])};
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e);
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('حصل خطأ: $e')));
    }
  }

  // ───── الفئات ─────

  Future<void> _editGroup([GroupRec? g]) async {
    final r = await showDialog<_GroupResult>(
        context: context, builder: (_) => _GroupForm(existing: g));
    if (r == null) return;
    if (g == null && groups!.any((x) => x.name == r.name)) {
      _say('فيه فئة بنفس الاسم');
      return;
    }
    await _guard(() => GroupRepo.save(r.name, r.icon, oldName: g?.name));
  }

  Future<void> _deleteGroup(GroupRec g) async {
    final inGroup = secs.values.where((v) => v.sec.group == g.name).toList();
    final q = inGroup.fold<int>(0, (s, v) => s + v.items.length);
    if (!await confirmDialog(
        context, 'حذف فئة "${g.name}"؟ هتتحذف ${inGroup.length} فقرة و$q سؤال فيها.',
        ok: 'احذف')) {
      return;
    }
    await _guard(() => GroupRepo.delete(g.name));
  }

  // ───── الفقرات ─────

  Future<void> _editSection({_SecView? existing, String? group}) async {
    final r = await showDialog<Section>(
      context: context,
      builder: (_) => _SectionForm(
          existing: existing?.sec, groups: groups!, initialGroup: group ?? existing?.sec.group),
    );
    if (r == null) return;
    if ((existing == null || existing.sec.name != r.name) && secs.containsKey(r.name)) {
      _say('فيه فقرة بنفس الاسم');
      return;
    }
    await _guard(() => SectionRepo.save(r, oldName: existing?.sec.name));
  }

  Future<void> _deleteSection(_SecView v) async {
    if (!await confirmDialog(
        context, 'حذف "${v.sec.name}"؟ هتتحذف الفقرة و${v.items.length} سؤال فيها.',
        ok: 'احذف')) {
      return;
    }
    await _guard(() => SectionRepo.delete(v.sec.name));
  }

  Future<void> _open(_SecView v) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HaaraQuestionsScreen(section: v.sec)));
    if (mounted) _load();
  }

  void _say(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة أسئلة حارة المثقفين'),
        actions: [
          const ThemeToggleButton(),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'export') await runBankExport(context, kBankSpecs['haara']!);
              if (v == 'import') {
                if (await runBankImport(context, kBankSpecs['haara']!)) _load();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export', child: Text('تصدير الأسئلة')),
              PopupMenuItem(value: 'import', child: Text('استيراد الأسئلة')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editGroup(),
        icon: const Icon(Icons.add),
        label: const Text('فئة جديدة'),
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (error != null) return Center(child: Text('مشكلة: $error'));
    final g = groups;
    if (g == null) return const Center(child: CircularProgressIndicator());
    final loose = secs.values.where((v) => v.sec.group == null).toList()
      ..sort((a, b) => a.sec.name.compareTo(b.sec.name));
    if (g.isEmpty && loose.isEmpty) {
      return const EmptyNote('مفيش فئات. دوس "فئة جديدة" وضيف فقراتك.');
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 90),
          children: [
            for (final grp in g) _groupCard(grp),
            if (loose.isNotEmpty) _looseCard(loose),
          ],
        ),
      ),
    );
  }

  Widget _groupCard(GroupRec grp) {
    final t = context.tk;
    final list = secs.values.where((v) => v.sec.group == grp.name).toList()
      ..sort((a, b) => a.sec.name.compareTo(b.sec.name));
    final q = list.fold<int>(0, (s, v) => s + v.items.length);
    return Panel(
      padding: const EdgeInsets.all(6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          dense: true,
          leading: Icon(iconFor(grp.icon), color: t.primary, size: 30),
          title: Text(grp.name,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          subtitle: Text('${list.length} فقرة · $q سؤال'),
          trailing: PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') _editGroup(grp);
              if (v == 'delete') _deleteGroup(grp);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('تعديل الفئة')),
              PopupMenuItem(value: 'delete', child: Text('حذف الفئة')),
            ],
          ),
        ),
        for (final v in list) _sectionTile(v),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _editSection(group: grp.name),
            icon: const Icon(Icons.add),
            label: const Text('فقرة جديدة'),
          ),
        ),
      ]),
    );
  }

  Widget _looseCard(List<_SecView> list) {
    return Panel(
      padding: const EdgeInsets.all(6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ListTile(
          dense: true,
          leading: Icon(Icons.folder_open),
          title: Text('فقرات بدون فئة', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        ),
        for (final v in list) _sectionTile(v),
      ]),
    );
  }

  Widget _sectionTile(_SecView v) {
    final t = context.tk;
    final counts = kHaaraLevels.map((l) => '$l: ${v.countAt(l)}').join('  ·  ');
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 3),
      decoration: BoxDecoration(
        color: tint(t.text, 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        dense: true,
        onTap: () => _open(v),
        leading: SectionImage(mediaId: v.sec.mediaId, iconKey: v.sec.icon, size: 44, radius: 10),
        title: Text(v.sec.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${v.items.length} سؤال'),
          Text(counts, textDirection: TextDirection.ltr),
          if (v.sec.acting) const Text('فقرة تمثيل'),
          if (!v.playable)
            Text('ناقصة ${v.missing} سؤال - مش هتظهر في اللعبة لحد ما يبقى فيها سؤالين على الأقل في كل مستوى',
                style: TextStyle(color: t.wrong)),
        ]),
        trailing: PopupMenuButton<String>(
          onSelected: (x) {
            if (x == 'edit') _editSection(existing: v);
            if (x == 'delete') _deleteSection(v);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('تعديل الفقرة')),
            PopupMenuItem(value: 'delete', child: Text('حذف الفقرة')),
          ],
        ),
      ),
    );
  }
}

// ───────────── نماذج الفئة والفقرة ─────────────

Widget _iconPicker(BuildContext context, String? selected, ValueChanged<String> onPick) {
  final t = context.tk;
  return Wrap(spacing: 6, runSpacing: 6, children: [
    for (final e in kCategoryIcons.entries)
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onPick(e.key),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: selected == e.key ? tint(t.gold, 0.3) : null,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected == e.key ? t.gold : tint(t.text, 0.15), width: 2),
          ),
          child: Icon(e.value, size: 22, color: t.primary),
        ),
      ),
  ]);
}

class _GroupResult {
  final String name;
  final String icon;
  _GroupResult(this.name, this.icon);
}

class _GroupForm extends StatefulWidget {
  final GroupRec? existing;
  const _GroupForm({this.existing});
  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  late final TextEditingController name = TextEditingController(text: widget.existing?.name ?? '');
  late String icon = widget.existing?.icon ?? 'quiz';
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'فئة جديدة' : 'تعديل الفئة'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
                controller: name,
                decoration: InputDecoration(labelText: 'اسم الفئة', errorText: error)),
            const SizedBox(height: 10),
            const Text('الأيقونة', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            _iconPicker(context, icon, (k) => setState(() => icon = k)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final n = name.text.trim();
            if (n.isEmpty) {
              setState(() => error = 'الاسم مطلوب');
              return;
            }
            Navigator.pop(context, _GroupResult(n, icon));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _SectionForm extends StatefulWidget {
  final Section? existing;
  final List<GroupRec> groups;
  final String? initialGroup;
  const _SectionForm({this.existing, required this.groups, this.initialGroup});
  @override
  State<_SectionForm> createState() => _SectionFormState();
}

class _SectionFormState extends State<_SectionForm> {
  late final TextEditingController name = TextEditingController(text: widget.existing?.name ?? '');
  late String icon = widget.existing?.icon ?? 'quiz';
  late String? group = widget.initialGroup;
  late bool acting = widget.existing?.acting ?? false;
  String? mediaId;
  final Set<String> created = {};
  bool done = false;
  String? error;

  @override
  void initState() {
    super.initState();
    mediaId = widget.existing?.mediaId;
  }

  @override
  void dispose() {
    name.dispose();
    if (!done) {
      for (final id in created) {
        MediaStore.delete(id);
      }
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: kIsWebPlatform);
    final file = r?.files.single;
    if (file == null) return;
    final fe = file.name.contains('.') ? file.name.substring(file.name.lastIndexOf('.')) : '.png';
    final a = await MediaStore.importBytes(await pickedBytes(file), 'image', fe, name: file.name);
    created.add(a.id);
    if (mounted) setState(() => mediaId = a.id);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'فقرة جديدة' : 'تعديل الفقرة'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<String>(
              value: widget.groups.any((g) => g.name == group) ? group : null,
              decoration: const InputDecoration(labelText: 'الفئة'),
              items: [
                for (final g in widget.groups) DropdownMenuItem(value: g.name, child: Text(g.name)),
              ],
              onChanged: (v) => setState(() => group = v),
            ),
            const SizedBox(height: 8),
            TextField(
                controller: name,
                decoration: InputDecoration(labelText: 'اسم الفقرة', errorText: error)),
            const SizedBox(height: 10),
            Row(children: [
              SectionImage(mediaId: mediaId, iconKey: icon, size: 70),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(spacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.add_photo_alternate),
                    label: Text(mediaId == null ? 'صورة الفقرة' : 'تغيير الصورة'),
                  ),
                  if (mediaId != null)
                    TextButton(onPressed: () => setState(() => mediaId = null), child: const Text('إزالة')),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            const Text('الأيقونة (بتظهر لو مفيش صورة)', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            _iconPicker(context, icon, (k) => setState(() => icon = k)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('فقرة تمثيل'),
              subtitle: const Text('المقدّم هو اللي بيحكم والإجابة اختيارية'),
              value: acting,
              onChanged: (v) => setState(() => acting = v),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () {
            final n = name.text.trim();
            if (n.isEmpty) {
              setState(() => error = 'الاسم مطلوب');
              return;
            }
            // صور اتضافت ثم استُبدلت قبل الحفظ تتمسح.
            for (final id in created.where((e) => e != mediaId)) {
              MediaStore.delete(id);
            }
            done = true;
            Navigator.pop(
                context, Section(n, group: group, mediaId: mediaId, icon: icon, acting: acting));
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

// ───────────── أسئلة فقرة واحدة (مقسمة بالنقاط) ─────────────

class HaaraQuestionsScreen extends StatefulWidget {
  final Section section;
  const HaaraQuestionsScreen({super.key, required this.section});
  @override
  State<HaaraQuestionsScreen> createState() => _HaaraQuestionsScreenState();
}

class _HaaraQuestionsScreenState extends State<HaaraQuestionsScreen> {
  List<BankItem> items = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await BankRepo.items('haara', category: widget.section.name);
    if (!mounted) return;
    setState(() {
      items = r;
      loading = false;
    });
  }

  Future<void> _edit({BankItem? item, String? level}) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => ItemEditor(
              spec: kBankSpecs['haara']!,
              item: item,
              fixedCategory: widget.section.name,
              initialLevel: level,
              answerOptional: widget.section.acting,
            )));
    if (ok == true) _load();
  }

  Future<void> _delete(BankItem it) async {
    if (await confirmDialog(context, 'تحذف السؤال ده؟', ok: 'حذف')) {
      await BankRepo.delete(it);
      _load();
    }
  }

  Widget _level(String l) {
    final t = context.tk;
    final list = items.where((i) => i.level == l).toList();
    final short = list.length < kMinPerLevel;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text(
              short
                  ? '$l نقطة (${list.length}) - ناقص ${kMinPerLevel - list.length}'
                  : '$l نقطة (${list.length})',
              style: TextStyle(
                  fontWeight: FontWeight.w900, fontSize: 16, color: short ? t.wrong : null)),
        ),
        IconButton(
            tooltip: 'سؤال جديد بـ $l',
            onPressed: () => _edit(level: l),
            icon: const Icon(Icons.add_circle_outline)),
      ]),
      for (final it in list)
        Panel(
          padding: EdgeInsets.zero,
          child: ListTile(
            dense: true,
            title: Text(it.text.isEmpty ? 'سؤال بوسائط' : it.text,
                maxLines: 3, overflow: TextOverflow.ellipsis),
            subtitle: (it.answer ?? '').isEmpty ? null : Text('الإجابة: ${it.answer}'),
            onTap: () => _edit(item: it),
            trailing: IconButton(
                tooltip: 'حذف',
                onPressed: () => _delete(it),
                icon: const Icon(Icons.delete_outline)),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.section.name), actions: const [ThemeToggleButton()]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('سؤال جديد'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 700;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
                child: wide
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        for (final l in kHaaraLevels)
                          Expanded(
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: _level(l))),
                      ])
                    : Column(children: [for (final l in kHaaraLevels) _level(l)]),
              );
            }),
    );
  }
}
