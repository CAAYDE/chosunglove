import 'dart:io';

import 'package:chosung_game/game/daily_schedule.dart';
import 'package:chosung_game/game/game_controller.dart';
import 'package:chosung_game/game/hangul.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('hangul', () {
    test('toChoseong', () {
      expect(toChoseong('사과'), 'ㅅㄱ');
      expect(toChoseong('초성게임'), 'ㅊㅅㄱㅇ');
      expect(toChoseong('까치'), 'ㄲㅊ');
      expect(toChoseong('a1'), 'a1');
    });

    test('isHangulWord', () {
      expect(isHangulWord('감사', 2), isTrue);
      expect(isHangulWord('감', 2), isFalse);
      expect(isHangulWord('감ㅅ', 2), isFalse);
      expect(isHangulWord('감사원', 2), isFalse);
    });

    test('normalizeInput removes spaces', () {
      expect(normalizeInput(' 감 사 '), '감사');
    });
  });

  group('DailySchedule (UTC-7 = 한국 오후 4시 교체)', () {
    final s = DailySchedule(epoch: DateTime.utc(2026, 12, 13), list: ['ㄱㅅ', 'ㅂㄷ', 'ㅅㄹ']);

    test('한국 시간 오후 3시 59분까지는 전날 초성', () {
      final kst1559 = DateTime.utc(2026, 12, 14, 6, 59); // KST 12/14 15:59
      expect(DailySchedule.gameDate(kst1559), DateTime.utc(2026, 12, 13));
      expect(s.chosungFor(DailySchedule.gameDate(kst1559)), 'ㄱㅅ');
    });

    test('한국 시간 오후 4시에 다음 초성', () {
      final kst1600 = DateTime.utc(2026, 12, 14, 7, 0); // KST 12/14 16:00
      final d = DailySchedule.gameDate(kst1600);
      expect(d, DateTime.utc(2026, 12, 14));
      expect(s.chosungFor(d), 'ㅂㄷ');
      expect(s.puzzleNumber(d), 2);
    });

    test('목록이 끝나면 처음부터, epoch 이전에도 동작', () {
      expect(s.chosungFor(DateTime.utc(2026, 12, 16)), 'ㄱㅅ');
      expect(s.chosungFor(DateTime.utc(2026, 12, 12)), 'ㅅㄹ');
    });

    test('다음 초성까지 남은 시간', () {
      final kst1500 = DateTime.utc(2026, 12, 14, 6, 0); // KST 15:00
      expect(DailySchedule.untilNext(kst1500), const Duration(hours: 1));
    });
  });

  group('실제 assets 데이터', () {
    final dict = WordDictionary.parse(File('assets/data/dict.json').readAsStringSync());
    final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());

    test('사전 판정', () {
      expect(dict.isValid('ㄱㅅ', '감사'), isTrue);
      expect(dict.isCommon('ㄱㅅ', '감사'), isTrue);
      expect(dict.isValid('ㄱㅅ', '갬숙'), isFalse);
      expect(dict.isValid('ㅂㅅ', '병신'), isFalse, reason: '금칙어');
      expect(dict.isValid('ㅅㅈ', '사정'), isTrue, reason: '숨김 단어는 정답 인정');
      expect(dict.isCommon('ㅅㅈ', '사정'), isTrue, reason: '숨김 단어는 희귀 단어로 표시되면 안 됨');
      expect(dict.missableFor('ㅅㅈ').contains('사정'), isFalse, reason: '숨김 단어는 놓친 단어에 안 나옴');
      expect(dict.missableFor('ㄱㅅ').contains('감사'), isTrue);
    });

    test('희귀 단어는 2점, 흔한 단어와 쉬운 말의 어근, 요즘 말은 1점', () {
      expect(dict.pointsFor('ㄱㅅ', '감사'), 1);
      expect(dict.pointsFor('ㅅㅈ', '사정'), 1, reason: '숨김 단어');
      for (final (c, w) in [
        ('ㅍㅂ', '풍부'),
        ('ㅇㅁ', '예민'),
        ('ㅅㅈ', '솔직'),
        ('ㅇㅈ', '우직'),
        ('ㅇㅍ', '악플'),
        ('ㅇㅆ', '인싸'),
        ('ㅆㄴ', '썸남'),
      ]) {
        expect(dict.pointsFor(c, w), 1, reason: w);
        expect(dict.missableFor(c).contains(w), isFalse, reason: w);
      }
      expect(dict.pointsFor('ㄱㅅ', '각사'), 2);

      final g = GameController(chosung: 'ㄱㅅ', dictionary: dict)..start();
      g.submit('감사');
      expect(g.score, 1);
      g.submit('각사');
      expect(g.score, 3);
      g.submit('각사');
      expect(g.score, 3, reason: '같은 단어는 한 번만');
      expect(g.found.length, 2);
      g.dispose();

      final saved = DailyRecord.fromJson(DailyRecord(chosung: 'ㄱㅅ', words: ['감사', '각사'], score: 3).toJson());
      expect(saved.score, 3);
    });

    test('일정표의 모든 초성은 흔한 단어 30개 이상', () {
      for (final c in schedule.list) {
        expect(dict.missableFor(c).length, greaterThanOrEqualTo(30), reason: c);
      }
    });
  });

  group('GameController', () {
    final dict = WordDictionary.parse(File('assets/data/dict.json').readAsStringSync());
    GameController make() => GameController(chosung: 'ㄱㅅ', dictionary: dict);

    test('정답, 중복, 오타, 초성 다름은 목숨 유지', () {
      final g = make()..start();
      expect(g.submit('감사'), SubmitOutcome.correct);
      expect(g.submit('감 사'), SubmitOutcome.duplicate);
      expect(g.submit('감'), SubmitOutcome.notTwoSyllables);
      expect(g.submit('사과'), SubmitOutcome.wrongChosung);
      expect(g.score, 1);
      expect(g.lives, 3);
      g.dispose();
    });

    test('사전에 없는 단어 3번이면 종료', () {
      final g = make()..start();
      expect(g.submit('갬숙'), SubmitOutcome.notInDictionary);
      expect(g.lives, 2);
      g.submit('갬삭');
      g.submit('갬속');
      expect(g.phase, GamePhase.over);
      expect(g.endReason, EndReason.outOfLives);
      expect(g.submit('감사'), SubmitOutcome.ignored);
      g.dispose();
    });

    test('부활하면 목숨 1개로 이어서', () {
      final g = make()..start();
      g.submit('갬숙');
      g.submit('갬삭');
      g.submit('갬속');
      final before = g.remaining;
      g.revive();
      expect(g.phase, GamePhase.playing);
      expect(g.lives, 1);
      expect(g.endReason, isNull);
      // 오늘의 초성 부활: 시간은 그대로
      expect(g.remaining, lessThanOrEqualTo(before));
      expect(g.remaining, greaterThan(before - const Duration(seconds: 1)));
      g.dispose();
    });

    test('연습 부활은 남은 시간에 더해 준다', () {
      final g = make()..start();
      g.submit('갬숙');
      g.submit('갬삭');
      g.submit('갬속');
      final before = g.remaining;
      g.revive(extraTime: const Duration(seconds: 30));
      expect(g.remaining, greaterThan(before + const Duration(seconds: 29)));
      g.dispose();
    });

    test('목숨이 아닌 이유로 끝났으면 부활 안 됨', () {
      final g = make()..start();
      g.quit();
      g.revive(extraTime: const Duration(seconds: 30));
      expect(g.phase, GamePhase.over);
      expect(g.endReason, EndReason.quit);
      g.dispose();
    });

    test('중간에 그만두면 quit으로 종료', () {
      final g = make()..start();
      g.submit('감사');
      g.quit();
      expect(g.phase, GamePhase.over);
      expect(g.endReason, EndReason.quit);
      expect(g.score, 1);
      g.dispose();
    });

    test('시작 전에는 입력 무시', () {
      final g = make();
      expect(g.submit('감사'), SubmitOutcome.ignored);
      g.dispose();
    });
  });
}
