import 'dart:convert';

class MediaAsset {
  final String id;
  final String type; // image | audio | video
  final String path; // اسم الملف داخل مجلد media
  final String? name;
  final int createdAt;

  const MediaAsset({
    required this.id,
    required this.type,
    required this.path,
    this.name,
    required this.createdAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type,
        'path': path,
        'name': name,
        'created_at': createdAt,
      };

  factory MediaAsset.fromMap(Map<String, Object?> m) => MediaAsset(
        id: m['id'] as String,
        type: m['type'] as String,
        path: m['path'] as String,
        name: m['name'] as String?,
        createdAt: (m['created_at'] as int?) ?? 0,
      );
}

/// عنصر محتوى عام في أي بنك. الحقول الخاصة بكل لعبة (قوائم الإجابات/التلميحات...) في [extra].
class BankItem {
  String id;
  String bank;
  String? category;
  String? level;
  String text;
  String? answer;
  Map<String, dynamic> extra;
  String? mediaId;
  String? answerMediaId;
  int createdAt;

  BankItem({
    required this.id,
    required this.bank,
    this.category,
    this.level,
    this.text = '',
    this.answer,
    Map<String, dynamic>? extra,
    this.mediaId,
    this.answerMediaId,
    int? createdAt,
  })  : extra = extra ?? <String, dynamic>{},
        createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  List<String> listOf(String key) {
    final v = extra[key];
    if (v is List) return v.map((e) => e.toString()).toList();
    return <String>[];
  }

  String? extraText(String key) {
    final v = extra[key];
    return v?.toString();
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'bank': bank,
        'category': category,
        'level': level,
        'text': text,
        'answer': answer,
        'extra': jsonEncode(extra),
        'media_id': mediaId,
        'answer_media_id': answerMediaId,
        'created_at': createdAt,
      };

  factory BankItem.fromMap(Map<String, Object?> m) {
    Map<String, dynamic> ex = {};
    final raw = m['extra'] as String?;
    if (raw != null && raw.isNotEmpty) {
      final d = jsonDecode(raw);
      if (d is Map) ex = Map<String, dynamic>.from(d);
    }
    return BankItem(
      id: m['id'] as String,
      bank: m['bank'] as String,
      category: m['category'] as String?,
      level: m['level'] as String?,
      text: (m['text'] as String?) ?? '',
      answer: m['answer'] as String?,
      extra: ex,
      mediaId: m['media_id'] as String?,
      answerMediaId: m['answer_media_id'] as String?,
      createdAt: (m['created_at'] as int?) ?? 0,
    );
  }

  /// نسخة JSON كاملة تُحفظ داخل حالة الجلسة حتى يعمل الاسترجاع بدون الاعتماد على تعديلات لاحقة.
  Map<String, dynamic> toJson() => {
        'id': id,
        'bank': bank,
        'category': category,
        'level': level,
        'text': text,
        'answer': answer,
        'extra': extra,
        'mediaId': mediaId,
        'answerMediaId': answerMediaId,
      };

  factory BankItem.fromJson(Map<String, dynamic> j) => BankItem(
        id: j['id'] as String,
        bank: j['bank'] as String,
        category: j['category'] as String?,
        level: j['level'] as String?,
        text: (j['text'] as String?) ?? '',
        answer: j['answer'] as String?,
        extra: Map<String, dynamic>.from((j['extra'] as Map?) ?? {}),
        mediaId: j['mediaId'] as String?,
        answerMediaId: j['answerMediaId'] as String?,
      );
}

class LevelDef {
  final String key;
  final String label;
  const LevelDef(this.key, this.label);
}

/// وصف بنك المحتوى: الحقول المطلوبة وقواعد التحقق. يُستخدم في المحرّر والاستيراد.
class BankSpec {
  final String key;
  final String title;
  final bool hasCategory;
  final List<LevelDef> levels;
  final String? textLabel; // null = لا يوجد حقل نص رئيسي
  final String? answerLabel; // null = لا توجد إجابة نصية
  final String? extraTextKey;
  final String? extraTextLabel;
  final String? listKey;
  final String? listLabel;
  final int listMin;
  final int listMax;
  final bool listFixed;
  final List<String> mediaTypes; // وسائط السؤال المسموحة
  final List<String> answerMediaTypes; // وسائط الإجابة المسموحة
  final bool hasRules; // قواعد اختيارية (3 نصوص) تحت الكلمة

  const BankSpec({
    required this.key,
    required this.title,
    this.hasCategory = false,
    this.levels = const [],
    this.textLabel,
    this.answerLabel,
    this.extraTextKey,
    this.extraTextLabel,
    this.listKey,
    this.listLabel,
    this.listMin = 0,
    this.listMax = 0,
    this.listFixed = false,
    this.mediaTypes = const [],
    this.answerMediaTypes = const [],
    this.hasRules = false,
  });

  String levelLabel(String? key) {
    for (final l in levels) {
      if (l.key == key) return l.label;
    }
    return key ?? '';
  }

  /// يرجع نص الخطأ أو null لو العنصر سليم.
  String? validate(BankItem it) {
    if (textLabel != null && it.text.trim().isEmpty) {
      return '$textLabel مطلوب';
    }
    if (hasCategory && (it.category ?? '').trim().isEmpty) {
      return 'التصنيف مطلوب';
    }
    if (levels.isNotEmpty && !levels.any((l) => l.key == it.level)) {
      return 'المستوى مطلوب';
    }
    if (answerLabel != null && (it.answer ?? '').trim().isEmpty) {
      return '$answerLabel مطلوب';
    }
    if (extraTextKey != null && (it.extraText(extraTextKey!) ?? '').trim().isEmpty) {
      return '$extraTextLabel مطلوب';
    }
    if (hasRules && it.extra.containsKey('rules')) {
      final r = it.listOf('rules').map((e) => e.trim()).toList();
      if (r.length != 3 || r.any((e) => e.isEmpty)) {
        return 'القواعد: لازم 3 نصوص مكتوبة (أو عطّل القواعد)';
      }
    }
    if (listKey != null) {
      final l = it.listOf(listKey!).map((e) => e.trim()).toList();
      if (l.any((e) => e.isEmpty)) return '$listLabel: يوجد عنصر فارغ';
      if (listFixed && l.length != listMax) {
        return '$listLabel: العدد لازم يكون $listMax بالظبط';
      }
      if (!listFixed && (l.length < listMin || l.length > listMax)) {
        return '$listLabel: العدد لازم يكون بين $listMin و $listMax';
      }
    }
    return null;
  }
}

const _colorLevels = [
  LevelDef('100', '100 نقطة'),
  LevelDef('200', '200 نقطة'),
  LevelDef('300', '300 نقطة'),
];

const _diffLevels = [
  LevelDef('easy', 'سهل'),
  LevelDef('medium', 'متوسط'),
  LevelDef('hard', 'صعب'),
];

const Map<String, BankSpec> kBankSpecs = {
  'haara': BankSpec(
    key: 'haara',
    title: 'حارة المثقفين',
    hasCategory: true,
    levels: _colorLevels,
    textLabel: 'السؤال',
    answerLabel: 'الإجابة',
    mediaTypes: ['image', 'audio', 'video'],
  ),
  'intesh': BankSpec(
    key: 'intesh',
    title: 'انتش واجري',
    textLabel: 'السؤال',
    answerLabel: 'الإجابة',
    mediaTypes: ['image', 'audio', 'video'],
  ),
  'shared': BankSpec(
    key: 'shared',
    title: 'عالصامت / همسة عتاب / وهي طايرة (بنك مشترك)',
    levels: _diffLevels,
    textLabel: 'الكلمة / النص',
    mediaTypes: ['image'],
    hasRules: true,
  ),
  'damanti': BankSpec(
    key: 'damanti',
    title: 'علي ضمانتي',
    levels: _diffLevels,
    textLabel: 'الكلمة / النص',
    mediaTypes: ['image'],
  ),
  'lehaf': BankSpec(
    key: 'lehaf',
    title: 'علي قد لحافك',
    textLabel: 'السؤال',
    listKey: 'answers',
    listLabel: 'الإجابات',
    listMin: 1,
    listMax: 50,
  ),
  'hidden': BankSpec(
    key: 'hidden',
    title: 'اللهو الخفي',
    answerLabel: 'الإجابة',
    listKey: 'clues',
    listLabel: 'التلميحات',
    listMin: 5,
    listMax: 5,
    listFixed: true,
    answerMediaTypes: ['image'],
  ),
  'elevator': BankSpec(
    key: 'elevator',
    title: 'الأسانسير',
    textLabel: 'السؤال',
    listKey: 'answers',
    listLabel: 'الإجابات',
    listMin: 13,
    listMax: 13,
    listFixed: true,
  ),
  'bomb': BankSpec(
    key: 'bomb',
    title: 'قنبلة موقوتة',
    textLabel: 'السؤال',
    answerLabel: 'الإجابة الصحيحة',
    extraTextKey: 'wrong',
    extraTextLabel: 'الإجابة الخاطئة',
  ),
};

const List<String> kBankOrder = [
  'haara',
  'intesh',
  'shared',
  'damanti',
  'lehaf',
  'hidden',
  'elevator',
  'bomb',
];

/// مستويات حارة المثقفين القديمة كانت بألوان؛ دلوقتي بالنقاط (100/200/300).
String? legacyHaaraLevel(String? l) =>
    const {'yellow': '100', 'orange': '200', 'red': '300'}[l] ?? l;
