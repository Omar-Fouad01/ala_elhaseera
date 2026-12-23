import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../core/sound.dart';
import '../core/util.dart';
import '../data/db.dart';
import '../data/media_store.dart';
import 'session_state.dart';

/// منسّق الجلسة: تسلسل الألعاب، نقاط الجلسة، بلن، الحفظ التلقائي، وتنظيف المحتوى المستخدم.
/// كل عملية كتابة تمر في طابور واحد عشان الترتيب يفضل سليم.
class SessionService extends ChangeNotifier {
  SessionService._(this.s);

  SessionState s;
  Future<void> _q = Future<void>.value();

  // ───────── إنشاء / استرجاع ─────────

  static Future<SessionService> create({
    required List<String> teams,
    required List<List<String>> players,
    required List<String> games,
  }) async {
    final err = validateSelection(games);
    if (err != null) throw ArgumentError(err);
    final st = SessionState(id: newId(), teams: teams, players: players, games: games);
    final svc = SessionService._(st);
    svc._enterGame(0);
    final now = DateTime.now().millisecondsSinceEpoch;
    await AppDb.db.insert('sessions', {
      'id': st.id,
      'status': 'active',
      'state_json': jsonEncode(st.toJson()),
      'created_at': now,
      'updated_at': now,
    });
    return svc;
  }

  static Future<SessionService?> loadActive() async {
    final r = await AppDb.db.query('sessions',
        where: "status = 'active'", orderBy: 'updated_at DESC', limit: 1);
    if (r.isEmpty) return null;
    final j = Map<String, dynamic>.from(jsonDecode(r.first['state_json'] as String) as Map);
    return SessionService._(SessionState.fromJson(j));
  }

  // ───────── مساعدات ─────────

  String teamName(int i) => s.teams[i];
  List<String> get teams => s.teams;
  int get current => s.current;
  GameDef get currentDef => gameDef(s.games[s.current]);
  bool get isLast => s.current >= s.games.length - 1;

  void _enterGame(int i) {
    s.current = i;
    if (s.games[i] == 'elevator') {
      // الأسانسير مستثناة من اختيار الفريق البادئ.
      s.phase = 'play';
      s.status[i] = 'playing';
      s.startTeam[i] = -1;
    } else {
      s.phase = 'pick';
    }
  }

  Future<void> _writeState(DatabaseExecutor ex) {
    return ex.update(
      'sessions',
      {
        'state_json': jsonEncode(s.toJson()),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'status': s.finished ? 'finished' : 'active',
      },
      where: 'id = ?',
      whereArgs: [s.id],
    );
  }

  Future<void> _enqueue(Future<void> Function() job) {
    final next = _q.then((_) => job());
    _q = next.catchError((Object _) {});
    return next;
  }

  Future<void> save() => _enqueue(() => _writeState(AppDb.db));

  // ───────── تقدم اللعب ─────────

  Future<void> chooseStart(int team) {
    s.startTeam[s.current] = team;
    s.phase = 'play';
    s.status[s.current] = 'playing';
    notifyListeners();
    return save();
  }

  /// حفظ حالة اللعبة الحالية (يُنادى بعد كل تغيير مهم).
  Future<void> saveGameState(int idx, Map<String, dynamic> json, List<int> scores) {
    s.gameStates['$idx'] = json;
    s.gameScores['$idx'] = List<int>.from(scores);
    return save();
  }

  /// تسجيل المحتوى المسحوب + حالة اللعبة في Transaction واحدة.
  Future<void> registerDraw(int idx, String bank, List<String> ids,
      Map<String, dynamic> json, List<int> scores) {
    s.gameStates['$idx'] = json;
    s.gameScores['$idx'] = List<int>.from(scores);
    return _enqueue(() async {
      await AppDb.db.transaction((txn) async {
        for (final id in ids) {
          await txn.insert(
            'content_usage',
            {'session_id': s.id, 'game_index': idx, 'bank': bank, 'item_id': id},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        await _writeState(txn);
      });
    });
  }

  /// إنهاء لعبة: نقطة جلسة للفائز (أو لكل فريق عند التعادل). آمنة ضد التكرار.
  Future<void> completeGame(
      int idx, Map<String, dynamic> json, List<int> scores, int? winner) {
    return _enqueue(() async {
      if (s.status[idx] == 'done') return;
      s.gameStates['$idx'] = json;
      s.gameScores['$idx'] = List<int>.from(scores);
      s.status[idx] = 'done';
      s.gameWinner['$idx'] = winner ?? -1;
      if (winner == null) {
        s.score[0] += 1;
        s.score[1] += 1;
      } else {
        s.score[winner] += 1;
      }
      final last = idx >= s.games.length - 1;
      s.phase = last ? 'finished' : 'between';
      await AppDb.db.transaction((txn) async {
        if (last) await _cleanup(txn);
        await _writeState(txn);
      });
      notifyListeners();
      Sound.play(last ? 'winner' : 'transition');
    });
  }

  Future<void> proceed() {
    return _enqueue(() async {
      if (s.phase != 'between') return;
      _enterGame(s.current + 1);
      await _writeState(AppDb.db);
      notifyListeners();
      Sound.play('transition');
    });
  }

  /// "اتحسمت" أو إلغاء الجلسة: يمسح فقط محتوى الألعاب اللي اتلعبت فعلاً.
  Future<void> endEarly() {
    return _enqueue(() async {
      if (s.finished) return;
      s.endedEarly = true;
      s.phase = 'finished';
      await AppDb.db.transaction((txn) async {
        await _cleanup(txn);
        await _writeState(txn);
      });
      notifyListeners();
      Sound.play('winner');
    });
  }

  Future<void> _cleanup(DatabaseExecutor txn) async {
    final rows = await txn.query('content_usage',
        where: 'session_id = ?', whereArgs: [s.id]);
    for (final r in rows) {
      final gi = r['game_index'] as int;
      if (gi < s.status.length && s.status[gi] == 'done') {
        final id = r['item_id'] as String;
        final it = await txn.query('bank_items', where: 'id = ?', whereArgs: [id]);
        if (it.isNotEmpty) {
          await MediaStore.delete(it.first['media_id'] as String?, ex: txn);
          await MediaStore.delete(it.first['answer_media_id'] as String?, ex: txn);
          await txn.delete('bank_items', where: 'id = ?', whereArgs: [id]);
        }
      }
    }
    await txn.delete('content_usage', where: 'session_id = ?', whereArgs: [s.id]);
  }

  // ───────── بلن ─────────

  /// الفرق المسموح لها بلن في المرحلة الحالية (بعد اللعبة الحالية).
  List<int> blanEligible() {
    if (s.current >= 3) return []; // لا بلن بين اللعبة 4 و5
    if (s.blanStage.containsKey('${s.current}')) return [];
    return [0, 1].where((t) => !s.blanUsed[t]).toList();
  }

  bool get blanStageTaken => s.blanStage.containsKey('${s.current}');

  Future<void> startBlan(int team) {
    s.blan = {'team': team, 'timer': null};
    notifyListeners();
    return save();
  }

  Future<void> cancelBlan() {
    s.blan = null;
    notifyListeners();
    return save();
  }

  Future<void> saveBlanTimer(Map<String, dynamic> timerJson) {
    if (s.blan == null) return Future<void>.value();
    s.blan!['timer'] = timerJson;
    return save();
  }

  /// تسجيل نتيجة بلن: الفرصة تُستهلك سواء صحيحة أو خاطئة، والصحيحة تضيف نقطة جلسة.
  Future<void> recordBlan(bool correct) {
    return _enqueue(() async {
      final b = s.blan;
      if (b == null) return;
      final team = b['team'] as int;
      if (s.blanUsed[team]) {
        s.blan = null;
        await _writeState(AppDb.db);
        notifyListeners();
        return;
      }
      s.blanUsed[team] = true;
      s.blanStage['${s.current}'] = team;
      if (correct) s.score[team] += 1;
      s.blan = null;
      await _writeState(AppDb.db);
      notifyListeners();
      Sound.play(correct ? 'correct' : 'wrong');
    });
  }
}
