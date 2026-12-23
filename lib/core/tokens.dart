import 'package:flutter/material.dart';

/// ألوان الهوية: باليت Cream/Navy/Gold/Brown (فاتح) و Midnight/Purple/Gold/Teal (داكن).
class Tk {
  final Color bg;
  final Color surface;
  final Color primary;
  final Color secondary;
  final Color gold;
  final Color turquoise;
  final Color text;
  final Color correct;
  final Color wrong;
  final Color neutral;
  final Color muted;
  final Color team1;
  final Color team2;

  const Tk({
    required this.bg,
    required this.surface,
    required this.primary,
    required this.secondary,
    required this.gold,
    required this.turquoise,
    required this.text,
    required this.correct,
    required this.wrong,
    required this.neutral,
    required this.muted,
    required this.team1,
    required this.team2,
  });

  /// الوضع الفاتح: Cream / Navy / Gold / Brown.
  static const light = Tk(
    bg: Color(0xFFFFF5E8),
    surface: Color(0xFFFFFBF5),
    primary: Color(0xFF17264B),
    secondary: Color(0xFF8B5735),
    gold: Color(0xFFF5B83D),
    turquoise: Color(0xFF2C3F73),
    text: Color(0xFF17264B),
    correct: Color(0xFF2E8B57),
    wrong: Color(0xFFC62F2F),
    neutral: Color(0xFF8B5735),
    muted: Color(0xFF7B7F8E),
    team1: Color(0xFF17264B),
    team2: Color(0xFFB07A10),
  );

  /// الوضع الداكن: Midnight / Deep Purple / Gold / Teal.
  static const dark = Tk(
    bg: Color(0xFF101832),
    surface: Color(0xFF29234D),
    primary: Color(0xFF28A99A),
    secondary: Color(0xFFFFB936),
    gold: Color(0xFFFFB936),
    turquoise: Color(0xFF28A99A),
    text: Color(0xFFFFF5E8),
    correct: Color(0xFF3CC17E),
    wrong: Color(0xFFFF5A5A),
    neutral: Color(0xFF8E86B5),
    muted: Color(0xFF9A9CBD),
    team1: Color(0xFF28A99A),
    team2: Color(0xFFFFB936),
  );

  /// لون الفريق: فاتح (نافي / ذهبي غامق)، داكن (تيل / ذهبي).
  Color team(int i) => i == 0 ? team1 : team2;

  /// درجة لون الفريق حسب الصعوبة (0 سهل = فاتح، 2 صعب = غامق).
  Color teamShade(int team, int level) {
    final base = this.team(team);
    final dark = bg.computeLuminance() < 0.5;
    // في الوضع الفاتح نفتّح السهل ناحية الأبيض، وفي الداكن نخفّفه ناحية الخلفية.
    final mixWith = dark ? bg : Colors.white;
    final amount = const [0.45, 0.22, 0.0][level.clamp(0, 2)];
    return Color.lerp(base, mixWith, amount)!;
  }

  /// لون مستوى النقاط (100/200/300) بنفس ألوان التطبيق القديم.
  Color levelColor(int level) {
    final dark = bg.computeLuminance() < 0.5;
    const light = [Color(0xFF17264B), Color(0xFF8B5735), Color(0xFFF5B83D)];
    const night = [Color(0xFF28A99A), Color(0xFFFFB936), Color(0xFF9C8CF2)];
    return (dark ? night : light)[level.clamp(0, 2)];
  }

  Color onLevelColor(int level) {
    final dark = bg.computeLuminance() < 0.5;
    if (dark) return const Color(0xFF101832);
    return level == 2 ? const Color(0xFF17264B) : const Color(0xFFFFF5E8);
  }

  /// لون كتابة مناسب فوق خلفية معينة.
  static Color onColor(Color c) =>
      c.computeLuminance() > 0.45 ? const Color(0xFF17264B) : Colors.white;
}

extension TkContext on BuildContext {
  Tk get tk =>
      Theme.of(this).brightness == Brightness.dark ? Tk.dark : Tk.light;
}

/// لون ثابت لكل وسيلة مساعدة (نفس اللون في كل الألعاب).
const Map<String, Color> kAidColors = {
  'mutab': Color(0xFF8E44AD),
  'emergency': Color(0xFFE53935),
  'second': Color(0xFF1E88E5),
  'steal': Color(0xFFF57C00),
  'hint': Color(0xFF00ACC1),
  'shoulder': Color(0xFF43A047),
  'pause': Color(0xFFD81B60),
  'mine': Color(0xFF6D4C41),
  'remove': Color(0xFF3949AB),
  'two': Color(0xFF7CB342),
};

/// ألوان متنوعة لبطاقات الإجابات (بتتكرر بالترتيب).
const List<Color> kAnswerColors = [
  Color(0xFF1E88E5),
  Color(0xFFE53935),
  Color(0xFF43A047),
  Color(0xFF8E44AD),
  Color(0xFFF57C00),
  Color(0xFF00ACC1),
  Color(0xFFD81B60),
  Color(0xFF7CB342),
];

Color aidColor(String key) => kAidColors[key] ?? const Color(0xFF607D8B);

Color tint(Color c, double opacity) =>
    c.withAlpha((opacity * 255).round().clamp(0, 255));

ThemeData buildTheme(Brightness b) {
  final t = b == Brightness.dark ? Tk.dark : Tk.light;
  final scheme = ColorScheme.fromSeed(seedColor: t.primary, brightness: b).copyWith(
    primary: t.primary,
    onPrimary: b == Brightness.dark ? t.bg : Colors.white,
    secondary: t.secondary,
    onSecondary: b == Brightness.dark ? t.bg : Colors.white,
    error: t.wrong,
    onError: Colors.white,
    surface: t.surface,
    onSurface: t.text,
  );
  final base = ThemeData(
    brightness: b,
    useMaterial3: true,
    visualDensity: VisualDensity.compact,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.bg,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: t.text, displayColor: t.text),
    appBarTheme: AppBarTheme(
      backgroundColor: t.primary,
      foregroundColor: b == Brightness.dark ? t.bg : Colors.white,
      centerTitle: true,
      toolbarHeight: 36,
      titleTextStyle: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w900,
        color: b == Brightness.dark ? t.bg : Colors.white,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 44),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 40),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
  );
}
