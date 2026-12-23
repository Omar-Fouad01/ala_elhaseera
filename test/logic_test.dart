import 'package:ala_el_haseera/data/models.dart';
import 'package:ala_el_haseera/session/scoring.dart';
import 'package:ala_el_haseera/session/session_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('حارة المثقفين', () {
    test('نقاط الألوان', () {
      expect(haaraPoints('100'), 100);
      expect(haaraPoints('200'), 200);
      expect(haaraPoints('300'), 300);
    });

    test('إجابة صحيحة عادية', () {
      final d = haaraDelta(
          color: '200', team: 0, mode: 'normal', mutab: false, correct: true);
      expect(d, [200, 0]);
    });

    test('إجابة خاطئة: لا خصم افتراضياً', () {
      final d = haaraDelta(
          color: '300', team: 1, mode: 'normal', mutab: false, correct: false);
      expect(d, [0, 0]);
    });

    test('المطب: يخصم من الخصم نقاط السؤال', () {
      final d = haaraDelta(
          color: '200', team: 0, mode: 'normal', mutab: true, correct: true);
      expect(d, [200, -200]);
      final h = haaraDelta(
          color: '300', team: 1, mode: 'normal', mutab: true, correct: true);
      expect(h, [-300, 300]);
    });

    test('ارمي لغم: الخصم يكسب لو صح ويخسر لو غلط', () {
      expect(
          haaraDelta(
              color: '100', team: 0, mode: 'mine', mutab: false, correct: true),
          [0, 100]);
      expect(
          haaraDelta(
              color: '100', team: 0, mode: 'mine', mutab: false, correct: false),
          [0, -100]);
    });

    test('اخطف بسرعة: الخاطف يكسب لو صح، ولا يخسر لو غلط', () {
      expect(
          haaraDelta(
              color: '300', team: 0, mode: 'steal', mutab: false, correct: true),
          [0, 300]);
      expect(
          haaraDelta(
              color: '300', team: 0, mode: 'steal', mutab: false, correct: false),
          [0, 0]);
    });
  });

  group('اللهو الخفي', () {
    test('النقاط بحسب التلميح', () {
      expect(hiddenPoints(1), 3);
      expect(hiddenPoints(2), 2);
      expect(hiddenPoints(3), 2);
      expect(hiddenPoints(4), 1);
      expect(hiddenPoints(5), 1);
    });
  });

  group('الأسانسير', () {
    test('نقاط الإجابات', () {
      expect(elevatorAnswerPoints(1), 1);
      expect(elevatorAnswerPoints(10), 10);
      expect(elevatorAnswerPoints(11), -1);
      expect(elevatorAnswerPoints(12), -2);
      expect(elevatorAnswerPoints(13), -3);
    });

    test('مكافأة 11 و12 و13 معاً', () {
      final a = List<int>.filled(13, -1);
      a[10] = 0;
      a[11] = 0;
      a[12] = 0;
      expect(elevatorTeamScore(a, 0), 6); // -6 تُلغى ثم +6
      expect(elevatorTeamScore(a, 1), 0);
    });

    test('إجابتين من التلاتة: الخصم الفعلي فقط', () {
      final a = List<int>.filled(13, -1);
      a[10] = 1;
      a[11] = 1;
      expect(elevatorTeamScore(a, 1), -3);
    });

    test('مجموع عادي', () {
      final a = List<int>.filled(13, -1);
      a[0] = 0;
      a[9] = 0;
      a[10] = 0;
      expect(elevatorTeamScore(a, 0), 1 + 10 - 1);
    });
  });

  group('قنبلة موقوتة', () {
    test('توزيع النقاط', () {
      expect(bombDelta('correct', 0), [1, 0]);
      expect(bombDelta('wrong', 0), [0, 0]);
      expect(bombDelta('opp', 0), [0, 1]);
      expect(bombDelta('opp', 1), [1, 0]);
    });
  });

  group('اختيار الألعاب', () {
    test('اختيار مفتوح: أي 5 ألعاب مختلفة', () {
      expect(validateSelection(['haara', 'sama', 'damanti', 'hidden', 'bomb']), isNull);
      expect(validateSelection(['haara', 'intesh', 'sama', 'hams', 'tayra']), isNull);
    });

    test('اختيارات غير صحيحة', () {
      expect(validateSelection(['haara', 'sama', 'damanti', 'hidden']), isNotNull);
      expect(
          validateSelection(['haara', 'sama', 'damanti', 'hidden', 'elevator', 'bomb']), isNotNull);
      expect(validateSelection(['haara', 'haara', 'damanti', 'hidden', 'bomb']), isNotNull);
    });
  });

  group('حالة الجلسة', () {
    test('تحويل JSON ذهاباً وإياباً', () {
      final s = SessionState(
        id: 'x',
        teams: ['أ', 'ب'],
        players: [
          ['1', '2'],
          ['3', '4']
        ],
        games: ['haara', 'sama', 'damanti', 'hidden', 'bomb'],
      );
      s.score = [2, 1];
      s.blanUsed = [true, false];
      s.blanStage = {'0': 0};
      s.gameStates['0'] = {'phase': 'board', 'n': 3};
      s.gameScores['0'] = [100, 50];
      final r = SessionState.fromJson(s.toJson());
      expect(r.score, [2, 1]);
      expect(r.blanUsed, [true, false]);
      expect(r.blanStage, {'0': 0});
      expect(r.gameStates['0']!['n'], 3);
      expect(r.gameScores['0'], [100, 50]);
      expect(r.games.length, 5);
    });
  });

  group('التحقق من البنوك', () {
    BankItem item(String bank, {String text = 't', String? answer, Map<String, dynamic>? extra, String? level, String? cat}) =>
        BankItem(id: 'i', bank: bank, text: text, answer: answer, extra: extra, level: level, category: cat);

    test('اللهو الخفي: 5 تلميحات بالظبط', () {
      final spec = kBankSpecs['hidden']!;
      expect(spec.validate(item('hidden', text: '', answer: 'x', extra: {'clues': ['1', '2', '3', '4']})), isNotNull);
      expect(spec.validate(item('hidden', text: '', answer: 'x', extra: {'clues': ['1', '2', '3', '4', '5']})), isNull);
    });

    test('الأسانسير: 13 إجابة بالظبط', () {
      final spec = kBankSpecs['elevator']!;
      expect(spec.validate(item('elevator', extra: {'answers': List.filled(12, 'a')})), isNotNull);
      expect(spec.validate(item('elevator', extra: {'answers': List.filled(13, 'a')})), isNull);
    });

    test('علي قد لحافك: من 1 إلى 50', () {
      final spec = kBankSpecs['lehaf']!;
      expect(spec.validate(item('lehaf', extra: {'answers': <String>[]})), isNotNull);
      expect(spec.validate(item('lehaf', extra: {'answers': List.filled(50, 'a')})), isNull);
      expect(spec.validate(item('lehaf', extra: {'answers': List.filled(51, 'a')})), isNotNull);
    });

    test('قنبلة موقوتة: لازم إجابة صحيحة وخاطئة', () {
      final spec = kBankSpecs['bomb']!;
      expect(spec.validate(item('bomb', answer: 'a', extra: {'wrong': ''})), isNotNull);
      expect(spec.validate(item('bomb', answer: 'a', extra: {'wrong': 'b'})), isNull);
    });

    test('حارة المثقفين: تصنيف ومستوى مطلوبين', () {
      final spec = kBankSpecs['haara']!;
      expect(spec.validate(item('haara', answer: 'a')), isNotNull);
      expect(spec.validate(item('haara', answer: 'a', level: '300', cat: 'عام')), isNull);
    });
  });
}
