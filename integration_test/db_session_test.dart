// اختبار تكاملي على جهاز/محاكي Android (SQLite حقيقي):
//   flutter test integration_test/db_session_test.dart -d <device>
import 'package:ala_el_haseera/data/bank_repo.dart';
import 'package:ala_el_haseera/data/db.dart';
import 'package:ala_el_haseera/data/models.dart';
import 'package:ala_el_haseera/session/session_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const games = ['haara', 'sama', 'damanti', 'hidden', 'bomb'];

Future<SessionService> newSession() => SessionService.create(
      teams: ['أ', 'ب'],
      players: [
        ['1', '2'],
        ['3', '4']
      ],
      games: List<String>.from(games),
    );

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    AppDb.db = await openAppDb(databaseFactory, inMemoryDatabasePath);
  });

  tearDown(() async {
    await AppDb.db.close();
  });

  test('عدد خطوات الترحيل = رقم إصدار القاعدة', () {
    expect(kMigrations.length, kDbVersion);
  });

  test('البيانات تفضل بعد إغلاق القاعدة وفتحها تاني (نفس الملف)', () async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'persist_test.db');
    await deleteDatabase(path);
    var db = await openAppDb(databaseFactory, path);
    AppDb.db = db;
    await BankRepo.save(BankItem(id: 'a', bank: 'intesh', text: 'سؤال', answer: 'جواب'));
    await db.close();

    db = await openAppDb(databaseFactory, path);
    AppDb.db = db;
    final items = await BankRepo.items('intesh');
    expect(items.length, 1);
    expect(items.first.answer, 'جواب');
    await db.close();
    await deleteDatabase(path);
    AppDb.db = await openAppDb(databaseFactory, inMemoryDatabasePath);
  });

  test('استرجاع الجلسة بعد "إغلاق التطبيق" بنفس الحالة', () async {
    final svc = await newSession();
    await svc.chooseStart(1);
    await svc.saveGameState(0, {'phase': 'board', 'turn': 1}, [300, 100]);

    final again = (await SessionService.loadActive())!;
    expect(again.s.id, svc.s.id);
    expect(again.s.phase, 'play');
    expect(again.s.startTeam[0], 1);
    expect(again.s.gameStates['0']!['turn'], 1);
    expect(again.s.gameScores['0'], [300, 100]);
  });

  test('إنهاء اللعبة مرتين لا يمنح نقطة الجلسة مرتين', () async {
    final svc = await newSession();
    await svc.chooseStart(0);
    await svc.completeGame(0, {'done': true}, [5, 3], 0);
    await svc.completeGame(0, {'done': true}, [5, 3], 0);
    expect(svc.s.score, [1, 0]);

    final again = (await SessionService.loadActive())!;
    expect(again.s.score, [1, 0]);
    expect(again.s.phase, 'between');
  });

  test('التعادل: نقطة لكل فريق', () async {
    final svc = await newSession();
    await svc.chooseStart(0);
    await svc.completeGame(0, {}, [2, 2], null);
    expect(svc.s.score, [1, 1]);
  });

  test('بلن: مرة لكل فريق، ولا فريقين في نفس المرحلة، ولا بعد اللعبة 4', () async {
    final svc = await newSession();
    await svc.chooseStart(0);
    await svc.completeGame(0, {}, [1, 0], 0);
    expect(svc.blanEligible(), [0, 1]);

    await svc.startBlan(0);
    await svc.recordBlan(false); // غلط: الفرصة تضيع
    expect(svc.s.score, [1, 0]);
    expect(svc.blanEligible(), isEmpty); // نفس المرحلة

    await svc.proceed();
    await svc.chooseStart(0);
    await svc.completeGame(1, {}, [0, 1], 1);
    expect(svc.blanEligible(), [1]); // الفريق 0 استخدمه خلاص

    await svc.startBlan(1);
    await svc.recordBlan(true);
    expect(svc.s.score, [1, 2]);

    await svc.proceed();
    await svc.chooseStart(0);
    await svc.completeGame(2, {}, [1, 0], 0);
    expect(svc.blanEligible(), isEmpty); // الفريقين استخدموه

    await svc.proceed();
    await svc.chooseStart(0);
    await svc.completeGame(3, {}, [1, 0], 0);
    expect(svc.current, 3);
    expect(svc.blanEligible(), isEmpty); // لا بلن بين 4 و5
  });

  test('اتحسمت: يمسح محتوى الألعاب المُلعوبة فقط', () async {
    await BankRepo.save(BankItem(id: 'h1', bank: 'haara', category: 'c', level: '300', text: 'q', answer: 'a'));
    await BankRepo.save(BankItem(id: 's1', bank: 'shared', level: 'easy', text: 'w'));
    final svc = await newSession();
    await svc.chooseStart(0);
    await svc.registerDraw(0, 'haara', ['h1'], {'x': 1}, [0, 0]);
    await svc.completeGame(0, {'x': 1}, [1, 0], 0);
    await svc.proceed();
    await svc.chooseStart(0);
    await svc.registerDraw(1, 'shared', ['s1'], {'y': 1}, [0, 0]); // اللعبة ما خلصتش
    await svc.endEarly();

    expect(await BankRepo.count('haara'), 0); // اتلعبت: اتمسح
    expect(await BankRepo.count('shared'), 1); // ما اتلعبتش: فضل
    expect(svc.s.finished, isTrue);
    expect(await SessionService.loadActive(), isNull);
  });

  test('الأسئلة ما بتتمسحش بنهاية اللعبة الفردية، بس بنهاية الجلسة', () async {
    await BankRepo.save(BankItem(id: 'h1', bank: 'haara', category: 'c', level: '300', text: 'q', answer: 'a'));
    final svc = await newSession();
    await svc.chooseStart(0);
    await svc.registerDraw(0, 'haara', ['h1'], {}, [0, 0]);
    await svc.completeGame(0, {}, [1, 0], 0);
    expect(await BankRepo.count('haara'), 1);
  });
}
