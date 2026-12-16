import 'package:chosung_game/game/records.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  DateTime day(int n) => DateTime.utc(2026, 12, 20).add(Duration(days: n));

  Future<Records> records([Map<String, Object> saved = const {}]) async {
    SharedPreferences.setMockInitialValues(saved);
    return Records(await SharedPreferences.getInstance());
  }

  /// 1.0 버전이 남긴 저장값 (보호권 항목 없음). 마지막 참여일은 [day] 0.
  Map<String, Object> v1(int streak) => {
    'daily_last': '2026-12-20',
    'daily_streak': streak,
    'daily_best_streak': streak,
  };

  Future<void> playDays(Records r, Iterable<int> days) async {
    for (final d in days) {
      await r.startDaily(day(d), 'ㄱㅅ');
    }
  }

  test('1.0에서 5일 → 업데이트 → 하루 빠짐 → 보호권 1개를 쓰고 6일', () async {
    final r = await records(v1(5));
    expect(r.currentStreak(day(1)), 5);
    expect(r.shieldsLeft(day(1)), 1);

    expect(r.currentStreak(day(2)), 5, reason: '홈에서도 끊긴 것으로 보이면 안 된다');
    expect(r.shieldsInUse(day(2)), 1);
    expect(r.shieldsLeft(day(2)), 0);

    await playDays(r, [2]);
    expect(r.currentStreak(day(2)), 6);
    expect(r.shieldsLeft(day(2)), 0);
    final event = r.streakEventFor(day(2))!;
    expect((event.streak, event.shieldsUsed, event.shieldEarned), (6, 1, false));
  });

  test('1.0에서 업데이트하고 빠지지 않으면 보호권을 쓰지 않고 이어진다', () async {
    final r = await records(v1(3));
    await playDays(r, [1]);
    expect(r.currentStreak(day(1)), 4);
    expect(r.shieldsLeft(day(1)), 1);
    expect(r.streakEventFor(day(1)), isNull);
  });

  test('보호권보다 많이 빠지면 끊기고, 보호권은 남는다', () async {
    final r = await records(v1(5));
    expect(r.currentStreak(day(3)), 0);
    expect(r.shieldsLeft(day(3)), 1);
    await playDays(r, [3]);
    expect(r.currentStreak(day(3)), 1);
    expect(r.shieldsLeft(day(3)), 1);
    expect(r.bestStreak, 5);
  });

  test('보호권이 없으면 하루만 빠져도 끊긴다', () async {
    final r = await records({...v1(5), 'streak_shields': 0});
    expect(r.currentStreak(day(2)), 0);
    await playDays(r, [2]);
    expect(r.currentStreak(day(2)), 1);
  });

  test('보호권 2개로 이틀을 막는다', () async {
    final r = await records({...v1(8), 'streak_shields': 2});
    expect(r.currentStreak(day(3)), 8);
    await playDays(r, [3]);
    expect(r.currentStreak(day(3)), 9);
    expect(r.shieldsLeft(day(3)), 0);
  });

  test('처음 하는 사람은 1일, 보호권 1개로 시작한다', () async {
    final r = await records();
    expect(r.currentStreak(day(0)), 0);
    expect(r.shieldsLeft(day(0)), 1);
    await playDays(r, [0]);
    expect(r.currentStreak(day(0)), 1);
    expect(r.shieldsLeft(day(0)), 1);
  });

  test('7일 연속마다 1개를 받고, 최대 2개를 넘지 않는다', () async {
    final r = await records();
    await playDays(r, [for (var i = 0; i < 6; i++) i]);
    expect(r.shieldsLeft(day(5)), 1);
    await playDays(r, [6]);
    expect(r.shieldsLeft(day(6)), 2);
    expect(r.streakEventFor(day(6))!.shieldEarned, isTrue);
    await playDays(r, [for (var i = 7; i < 14; i++) i]);
    expect(r.currentStreak(day(13)), 14);
    expect(r.shieldsLeft(day(13)), 2);
    expect(r.streakEventFor(day(13)), isNull, reason: '가득 차서 못 받았으면 받았다고 하지 않는다');
  });

  test('보호권을 쓰면서 7일째가 되면 쓰고 하나를 다시 받는다', () async {
    final r = await records(v1(6));
    await playDays(r, [2]);
    final event = r.streakEventFor(day(2))!;
    expect((event.streak, event.shieldsUsed, event.shieldEarned), (7, 1, true));
    expect(r.shieldsLeft(day(2)), 1);
  });

  test('광고 충전은 하루 1개, 최대 2개', () async {
    final r = await records({...v1(5), 'streak_shields': 0});
    expect(await r.chargeShield(day(0)), isTrue);
    expect(r.shieldsLeft(day(0)), 1);
    expect(r.canChargeShield(day(0)), isFalse, reason: '하루에 한 번');
    expect(await r.chargeShield(day(0)), isFalse);
    await playDays(r, [1]);
    expect(await r.chargeShield(day(1)), isTrue);
    expect(r.shieldsLeft(day(1)), 2);
    expect(r.canChargeShield(day(2)), isFalse, reason: '가득 참');
  });

  test('충전한 보호권으로 다음에 쉰 날을 막는다', () async {
    final r = await records({...v1(5), 'streak_shields': 0});
    await r.chargeShield(day(0));
    await playDays(r, [2]);
    expect(r.currentStreak(day(2)), 6);
    expect(r.shieldsLeft(day(2)), 0);
  });

  test('이미 끊긴 연속 기록은 충전해도 되살아나지 않고, 보호권도 그대로 남는다', () async {
    final r = await records({...v1(5), 'streak_shields': 0});
    await r.chargeShield(day(2));
    expect(r.currentStreak(day(2)), 0);
    expect(r.shieldsLeft(day(2)), 1);
    await playDays(r, [2]);
    expect(r.currentStreak(day(2)), 1);
    expect(r.shieldsLeft(day(2)), 1);
    expect(r.bestStreak, 5);
  });

  test('같은 날 다시 불러도 한 번만 계산한다', () async {
    final r = await records(v1(5));
    await playDays(r, [2, 2]);
    expect(r.currentStreak(day(2)), 6);
    expect(r.shieldsLeft(day(2)), 0);
  });
}
