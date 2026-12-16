import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// 예약할 알림 하나. [at]은 UTC.
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.showFor,
  });

  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// 뜬 뒤 이만큼 지나면 저절로 사라진다 (안 지운 알림이 쌓이거나, 지난 내용이 남지 않게).
  final Duration showFor;
}

/// 기기 알림 관문. 다음 앱에서도 재사용. 서버 없이 기기에 예약만 한다.
///
/// 모든 메서드는 예외를 던지지 않는다 (알림이 안 돼도 게임은 계속된다).
abstract class NotificationGate {
  bool get supported;

  /// 휴대폰 설정에서 이 앱의 알림이 허용돼 있는지.
  Future<bool> allowedBySystem();

  /// 알림 권한을 요청한다 (안드로이드 13 이상에서만 창이 뜬다). 허용돼 있으면 true.
  Future<bool> requestPermission();

  /// 휴대폰의 이 앱 알림 설정 화면을 연다.
  Future<void> openSystemSettings();

  /// 예약과 떠 있는 알림을 모두 지우고 [plan]으로 바꾼다.
  Future<void> replaceAll(List<PlannedNotification> plan);
}

/// 알림을 쓰지 않는 환경(테스트, 웹 미리보기)용.
class NoNotificationGate implements NotificationGate {
  const NoNotificationGate();

  @override
  bool get supported => false;

  @override
  Future<bool> allowedBySystem() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> openSystemSettings() async {}

  @override
  Future<void> replaceAll(List<PlannedNotification> plan) async {}
}

/// 안드로이드 구현.
///
/// 정확한 알람 권한은 쓰지 않는다 (심사 대상 권한). 대신 최대 1시간쯤 늦게 올 수 있다.
class LocalNotificationGate implements NotificationGate {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _init;

  /// 상태 표시줄 아이콘. 이름으로만 찾으므로 res/raw/keep.xml에서 축소 대상에서 빼 두었다.
  static const _icon = 'ic_notification';

  static NotificationDetails _details(Duration showFor) => NotificationDetails(
    android: AndroidNotificationDetails(
      'daily_reminder',
      '오늘의 초성 알림',
      channelDescription: '새 초성이 열릴 때와 연속 기록이 끊기기 전에 알려 줘요',
      color: const Color(0xFFFF5A36),
      timeoutAfter: showFor.inMilliseconds,
    ),
  );

  static void _log(String message) => debugPrint('[알림] $message');

  Future<AndroidFlutterLocalNotificationsPlugin?> _android() async {
    try {
      await (_init ??= _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)),
      ));
    } catch (_) {
      _init = null; // 다음에 다시 시도
      rethrow;
    }
    return _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  }

  @override
  bool get supported => true;

  @override
  Future<bool> allowedBySystem() async {
    try {
      return await (await _android())?.areNotificationsEnabled() ?? false;
    } catch (e) {
      _log('허용 상태 확인 실패: $e');
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      return await (await _android())?.requestNotificationsPermission() ?? false;
    } catch (e) {
      _log('권한 요청 실패: $e');
      return false;
    }
  }

  @override
  Future<void> openSystemSettings() async {
    try {
      await (await _android())?.openAppNotificationSettings();
    } catch (e) {
      _log('알림 설정 열기 실패: $e');
    }
  }

  @override
  Future<void> replaceAll(List<PlannedNotification> plan) async {
    try {
      await _android();
      await _plugin.cancelAll();
      for (final n in plan) {
        await _plugin.zonedSchedule(
          id: n.id,
          title: n.title,
          body: n.body,
          scheduledDate: tz.TZDateTime.from(n.at, tz.UTC),
          notificationDetails: _details(n.showFor),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      _log('예약 실패: $e');
    }
  }
}
