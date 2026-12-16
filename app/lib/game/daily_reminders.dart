import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/notifications/notification_gate.dart';
import 'daily_schedule.dart';
import 'records.dart';

/// 오늘의 초성 알림 규칙.
///
/// - 매일 오후 4시(한국 시간): 새 초성이 열렸다고 알린다. 앱을 [reminderDays]일 동안 안 열면 스스로 멈춘다.
/// - 오후 1시: 오늘도 쉬면 연속 기록이 끊기는 날에만, 끊기기 3시간 전에 한 번. 보호권으로 막을 수 있는 날은 조용히 둔다.
///
/// 사용자가 켠 경우에만 보낸다. 앱을 열거나 오늘의 초성을 시작할 때마다 [refresh]로 전부 다시 예약한다.
class DailyReminders extends ChangeNotifier {
  DailyReminders(this._prefs, {required this.records, required this.gate, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final SharedPreferences _prefs;
  final Records records;
  final NotificationGate gate;
  final DateTime Function() _now;

  static const _enabledKey = 'reminders_enabled';
  static const _offeredKey = 'reminders_offered';
  static const _postponedKey = 'reminders_offer_postponed';

  static const reminderDays = 7;

  /// 이보다 짧은 연속 기록은 끊긴다고 알리지 않는다.
  static const minStreakToWarn = 2;
  static const warnBefore = Duration(hours: 3);
  static const _warningId = 100;

  /// 새 초성 알림은 다음 날 알림이 오기 전에, 경고는 오후 4시 무렵에 사라진다 (최대 1시간 늦게 뜨는 것을 감안).
  static const _dailyShowFor = Duration(hours: 23);
  static const _warningShowFor = Duration(hours: 2);

  static const _messages = [
    ('새 초성이 열렸어요', '오늘은 60초에 몇 개나 떠오를까요?'),
    ('오늘의 초성이 바뀌었어요', '60초만 머리를 풀어 볼까요?'),
    ('새 초성이 기다리고 있어요', '아는 단어인데 막상 안 떠오르는 그 순간, 오늘도 도전해 보세요'),
    ('오늘의 랭킹이 새로 시작됐어요', '오늘의 초성으로 첫 기록을 남겨 보세요'),
  ];

  bool get supported => gate.supported;

  /// 사용자가 알림을 켰는지. 휴대폰 설정에서 막혀 있으면 켜져 있어도 오지 않는다.
  bool get enabled => _prefs.getBool(_enabledKey) ?? false;

  /// 알림을 켜고 권한을 요청한다. 휴대폰에서 허용되면 true.
  /// 거절해도 켠 상태로 둔다: 나중에 휴대폰 설정에서 허용하면 바로 오게 하려는 것.
  Future<bool> turnOn() async {
    await markOffered();
    await _prefs.setBool(_enabledKey, true);
    final allowed = await gate.requestPermission();
    await refresh();
    notifyListeners();
    return allowed;
  }

  Future<void> turnOff() async {
    await markOffered();
    await _prefs.setBool(_enabledKey, false);
    await refresh();
    notifyListeners();
  }

  /// 결과 화면에서 알림을 권할지. 평생 한 번만 권한다.
  /// 방금 로그인 창이 떴으면 한 번은 다음으로 미룬다 (첫 판에 창이 연달아 뜨지 않게).
  bool shouldOffer({required bool signInShown}) {
    if (!supported || enabled || (_prefs.getBool(_offeredKey) ?? false)) return false;
    if (signInShown && !(_prefs.getBool(_postponedKey) ?? false)) {
      _prefs.setBool(_postponedKey, true);
      return false;
    }
    return true;
  }

  Future<void> markOffered() => _prefs.setBool(_offeredKey, true);

  Future<void> _last = Future.value();

  /// 지금 기록에 맞춰 알림을 다시 예약한다. 겹쳐 불러도 차례로 처리한다.
  Future<void> refresh() {
    if (!supported) return Future.value();
    return _last = _last.then((_) => gate.replaceAll(enabled ? plan() : const []));
  }

  /// 앞으로 보낼 알림 목록.
  List<PlannedNotification> plan() {
    final now = _now().toUtc();
    final today = DailySchedule.gameDate(now);
    final result = <PlannedNotification>[];

    for (var i = 1; i <= reminderDays; i++) {
      final date = today.add(Duration(days: i));
      final (title, body) = _messages[date.difference(DateTime.utc(2026)).inDays % _messages.length];
      result.add(
        PlannedNotification(
          id: i,
          at: DailySchedule.opensAt(date),
          title: title,
          body: i == reminderDays ? '한동안 알림을 쉴게요. 생각날 때 언제든 놀러 오세요' : body,
          showFor: _dailyShowFor,
        ),
      );
    }

    final streak = records.currentStreak(today);
    if (streak >= minStreakToWarn) {
      // 아직 안 한 첫날부터 보호권 수만큼은 쉬어도 된다. 그다음 날까지 쉬면 끊긴다
      final firstOpen = records.hasPlayed(today) ? 1 : 0;
      final lastChance = today.add(Duration(days: firstOpen + records.shieldsLeft(today)));
      final at = DailySchedule.opensAt(lastChance.add(const Duration(days: 1))).subtract(warnBefore);
      if (at.isAfter(now)) {
        result.add(
          PlannedNotification(
            id: _warningId,
            at: at,
            title: '$streak일 연속 기록이 곧 끊겨요',
            body: '오후 4시 전에 오늘의 초성을 하면 이어져요',
            showFor: _warningShowFor,
          ),
        );
      }
    }
    return result;
  }
}
