import 'package:chosung_game/core/notifications/notification_gate.dart';
import 'package:chosung_game/game/daily_reminders.dart';
import 'package:chosung_game/game/records.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGate implements NotificationGate {
  bool grant = true;
  List<PlannedNotification> scheduled = const [];

  @override
  bool get supported => true;
  @override
  Future<bool> allowedBySystem() async => grant;
  @override
  Future<bool> requestPermission() async => grant;
  @override
  Future<void> openSystemSettings() async {}
  @override
  Future<void> replaceAll(List<PlannedNotification> plan) async => scheduled = plan;
}

void main() {
  late _FakeGate gate;
  late Records records;
  late DateTime now;

  final today = DateTime.utc(2026, 12, 20);

  /// 한국 시간을 UTC로.
  DateTime kst(int day, int hour, [int minute = 0]) => DateTime.utc(2026, 12, day, hour - 9, minute);

  Future<DailyReminders> reminders([Map<String, Object> saved = const {}]) async {
    SharedPreferences.setMockInitialValues(saved);
    final prefs = await SharedPreferences.getInstance();
    gate = _FakeGate();
    records = Records(prefs);
    now = kst(20, 18); // 게임 날짜 12월 20일, 오후 6시
    return DailyReminders(prefs, records: records, gate: gate, now: () => now);
  }

  /// 어제(12월 19일)까지 [streak]일 연속.
  Map<String, Object> streakUntilYesterday(int streak, {int shields = 0}) => {
    'daily_last': '2026-12-19',
    'daily_streak': streak,
    'streak_shields': shields,
  };

  PlannedNotification? warning(DailyReminders r) => r.plan().where((n) => n.title.contains('끊겨요')).firstOrNull;

  test('새 초성 알림은 내일부터 7일 동안 한국 시간 오후 4시', () async {
    final r = await reminders();
    expect(r.plan().map((n) => n.at), [for (var d = 21; d <= 27; d++) kst(d, 16)]);
    expect(r.plan().last.body, contains('쉴게요'));
  });

  test('오후 4시 직전에는 바로 다음 4시부터', () async {
    final r = await reminders();
    now = kst(20, 15, 59);
    expect(r.plan().first.at, kst(20, 16));
  });

  test('보호권이 없고 오늘 안 했으면 끊기기 3시간 전에 경고', () async {
    final r = await reminders(streakUntilYesterday(5));
    expect(warning(r)!.at, kst(21, 13));
    expect(warning(r)!.title, startsWith('5일'));
  });

  test('오늘의 초성을 하면 경고는 다음 날로 밀린다', () async {
    final r = await reminders(streakUntilYesterday(5));
    await records.startDaily(today, 'ㄱㅅ');
    expect(warning(r)!.at, kst(22, 13));
    expect(warning(r)!.title, startsWith('6일'));
  });

  test('보호권으로 막을 수 있는 날은 건너뛰고, 정말 끊기는 날에만 경고', () async {
    final r = await reminders(streakUntilYesterday(5, shields: 2));
    expect(warning(r)!.at, kst(23, 13));
  });

  test('경고 날짜까지 쉬면 실제로 끊긴다', () async {
    for (final shields in [0, 1, 2]) {
      final r = await reminders(streakUntilYesterday(5, shields: shields));
      final lastChance = today.add(Duration(days: shields));
      expect(warning(r)!.at, kst(21 + shields, 13));
      expect(records.currentStreak(lastChance), 5);
      expect(records.currentStreak(lastChance.add(const Duration(days: 1))), 0);
    }
  });

  test('경고 시각이 지났거나, 연속 기록이 짧거나 없으면 경고하지 않는다', () async {
    final r = await reminders(streakUntilYesterday(5));
    now = kst(21, 14);
    expect(warning(r), isNull);
    expect(warning(await reminders(streakUntilYesterday(1))), isNull);
    expect(warning(await reminders()), isNull);
  });

  test('켜기 전에는 예약하지 않고, 끄면 모두 지운다', () async {
    final r = await reminders();
    await r.refresh();
    expect(gate.scheduled, isEmpty);
    expect(await r.turnOn(), isTrue);
    expect(gate.scheduled, hasLength(7));
    await r.turnOff();
    expect(gate.scheduled, isEmpty);
  });

  test('권유는 평생 한 번, 로그인 창이 떴으면 한 번만 미룬다', () async {
    final r = await reminders();
    expect(r.shouldOffer(signInShown: true), isFalse);
    expect(r.shouldOffer(signInShown: true), isTrue, reason: '매번 로그인 창이 떠도 두 번째에는 권한다');
    await r.markOffered();
    expect(r.shouldOffer(signInShown: false), isFalse);
  });

  test('설정에서 직접 껐으면 다시 권하지 않는다', () async {
    final r = await reminders();
    await r.turnOn();
    await r.turnOff();
    expect(r.shouldOffer(signInShown: false), isFalse);
  });
}
