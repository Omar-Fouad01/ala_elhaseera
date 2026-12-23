class GameDef {
  final String key;
  final String title;
  final String bank;
  final int group;
  const GameDef(this.key, this.title, this.bank, this.group);
}

const List<GameDef> kGames = [
  GameDef('haara', 'حارة المثقفين', 'haara', 1),
  GameDef('intesh', 'انتش واجري', 'intesh', 1),
  GameDef('sama', 'عالصامت', 'shared', 2),
  GameDef('hams', 'همسة عتاب', 'shared', 2),
  GameDef('tayra', 'وهي طايرة', 'shared', 2),
  GameDef('damanti', 'علي ضمانتي', 'damanti', 3),
  GameDef('lehaf', 'علي قد لحافك', 'lehaf', 3),
  GameDef('hidden', 'اللهو الخفي', 'hidden', 4),
  GameDef('elevator', 'الأسانسير', 'elevator', 4),
  GameDef('bomb', 'قنبلة موقوتة', 'bomb', 4),
];

/// عدد الألعاب في الجلسة.
const int kGamesPerSession = 5;

GameDef gameDef(String key) => kGames.firstWhere((g) => g.key == key);

/// يرجع نص الخطأ، أو null لو الاختيار صحيح (5 ألعاب مختلفة، الاختيار مفتوح).
String? validateSelection(List<String> keys) {
  if (keys.toSet().length != keys.length) return 'فيه لعبة مكررة';
  for (final k in keys) {
    if (!kGames.any((g) => g.key == k)) return 'لعبة غير معروفة';
  }
  if (keys.length != kGamesPerSession) return 'لازم تختار $kGamesPerSession ألعاب بالظبط';
  return null;
}

class SessionState {
  String id;
  List<String> teams;
  List<List<String>> players;
  List<String> games;
  int current;

  /// pick | play | between | finished
  String phase;
  List<int> score;
  List<bool> blanUsed;

  /// مرحلة (بعد اللعبة رقم i) -> الفريق اللي استخدم بلن فيها
  Map<String, int> blanStage;
  List<String> status; // pending | playing | done
  List<int> startTeam; // -1 = غير محدد / لا ينطبق
  Map<String, Map<String, dynamic>> gameStates;
  Map<String, List<int>> gameScores;
  Map<String, int> gameWinner; // -1 = تعادل
  Map<String, dynamic>? blan;
  bool endedEarly;

  SessionState({
    required this.id,
    required this.teams,
    required this.players,
    required this.games,
    this.current = 0,
    this.phase = 'pick',
    List<int>? score,
    List<bool>? blanUsed,
    Map<String, int>? blanStage,
    List<String>? status,
    List<int>? startTeam,
    Map<String, Map<String, dynamic>>? gameStates,
    Map<String, List<int>>? gameScores,
    Map<String, int>? gameWinner,
    this.blan,
    this.endedEarly = false,
  })  : score = score ?? [0, 0],
        blanUsed = blanUsed ?? [false, false],
        blanStage = blanStage ?? {},
        status = status ?? List<String>.filled(games.length, 'pending'),
        startTeam = startTeam ?? List<int>.filled(games.length, -1),
        gameStates = gameStates ?? {},
        gameScores = gameScores ?? {},
        gameWinner = gameWinner ?? {};

  bool get finished => phase == 'finished';

  Map<String, dynamic> toJson() => {
        'id': id,
        'teams': teams,
        'players': players,
        'games': games,
        'current': current,
        'phase': phase,
        'score': score,
        'blanUsed': blanUsed,
        'blanStage': blanStage,
        'status': status,
        'startTeam': startTeam,
        'gameStates': gameStates,
        'gameScores': gameScores,
        'gameWinner': gameWinner,
        'blan': blan,
        'endedEarly': endedEarly,
      };

  factory SessionState.fromJson(Map<String, dynamic> j) {
    List<int> ints(dynamic v) => (v as List).map((e) => e as int).toList();
    return SessionState(
      id: j['id'] as String,
      teams: (j['teams'] as List).map((e) => e.toString()).toList(),
      players: (j['players'] as List)
          .map((l) => (l as List).map((e) => e.toString()).toList())
          .toList(),
      games: (j['games'] as List).map((e) => e.toString()).toList(),
      current: j['current'] as int,
      phase: j['phase'] as String,
      score: ints(j['score']),
      blanUsed: (j['blanUsed'] as List).map((e) => e == true).toList(),
      blanStage: Map<String, int>.from((j['blanStage'] as Map?) ?? {}),
      status: (j['status'] as List).map((e) => e.toString()).toList(),
      startTeam: ints(j['startTeam']),
      gameStates: ((j['gameStates'] as Map?) ?? {}).map(
          (k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map))),
      gameScores: ((j['gameScores'] as Map?) ?? {})
          .map((k, v) => MapEntry(k.toString(), ints(v))),
      gameWinner: Map<String, int>.from((j['gameWinner'] as Map?) ?? {}),
      blan: j['blan'] == null ? null : Map<String, dynamic>.from(j['blan'] as Map),
      endedEarly: j['endedEarly'] == true,
    );
  }
}
