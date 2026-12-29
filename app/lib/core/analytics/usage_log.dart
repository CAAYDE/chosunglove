import 'dart:async';

import '../settings/app_settings.dart';

/// 사용 기록을 받는 곳. 앱 코드는 이 인터페이스만 안다. 다음 앱에서도 재사용.
abstract class UsageGate {
  /// 받을 곳이 있는지. false면 설정에 스위치도 나오지 않는다.
  bool get available;

  /// 수집을 켜거나 끈다. 끄면 SDK가 저절로 모으는 것까지 멈춰야 한다.
  Future<void> setCollecting(bool on);

  Future<void> send(String name, Map<String, Object> params);
}

class NoUsageGate implements UsageGate {
  const NoUsageGate();

  @override
  bool get available => false;

  @override
  Future<void> setCollecting(bool on) async {}

  @override
  Future<void> send(String name, Map<String, Object> params) async {}
}

/// 사용 기록. 어떤 모드를 얼마나 하고 어떻게 끝나는지만 센다.
///
/// 이용자가 입력한 단어는 절대 넣지 않는다. 항목을 늘리면 개인정보처리방침도 먼저 고쳐야 한다.
class UsageLog {
  UsageLog(this._settings, {this.gate = const NoUsageGate()});

  final AppSettings _settings;
  final UsageGate gate;

  bool _started = false;

  bool get available => gate.available;

  bool get _on => available && _settings.usageLog;

  /// 저장된 설정대로 수집을 켜거나 끈다. 그 전에는 아무것도 보내지 않는다.
  Future<void> start() async {
    if (!available) return;
    await _guard(() => gate.setCollecting(_settings.usageLog));
    _started = true;
  }

  Future<void> setOn(bool on) async {
    _settings.usageLog = on;
    if (available) await _guard(() => gate.setCollecting(on));
  }

  void gameStart({required bool daily}) => _send('game_start', {'mode': _mode(daily)});

  void gameEnd({
    required bool daily,
    required int score,
    required int common,
    required int rare,
    required int rejected,
    required String reason,
    required bool revived,
  }) => _send('game_end', {
    'mode': _mode(daily),
    'score': score,
    'common_words': common,
    'rare_words': rare,
    'rejected_words': rejected,
    'end_reason': reason,
    'revived': revived ? 1 : 0,
  });

  static String _mode(bool daily) => daily ? 'daily' : 'practice';

  void _send(String name, Map<String, Object> params) {
    if (!_on || !_started) return;
    unawaited(_guard(() => gate.send(name, params)));
  }

  /// 기록이 실패해도 게임에는 영향이 없다.
  static Future<void> _guard(Future<void> Function() run) async {
    try {
      await run();
    } catch (_) {}
  }
}
