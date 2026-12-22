import 'dart:async';

import 'package:clock/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_gate.dart';

/// 새 버전 안내 타이밍 관리. 다음 앱에서도 재사용.
///
/// - 거절하면 같은 버전은 [declineWait] 뒤에, 받다가 실패하면 [retryWait] 뒤에 다시 묻는다. 더 새로운 버전은 바로 묻는다.
/// - 다 받은 뒤 다시 시작할지는 [restartWait]에 한 번만 묻는다.
class UpdatePrompter {
  UpdatePrompter(
    this._prefs, {
    required this.gate,
    this.declineWait = const Duration(days: 3),
    this.retryWait = const Duration(days: 1),
    this.restartWait = const Duration(days: 1),
    this.checkInterval = const Duration(minutes: 30),
  });

  final SharedPreferences _prefs;
  final UpdateGate gate;
  final Duration declineWait;
  final Duration retryWait;
  final Duration restartWait;

  /// 안내할 것이 없을 때 스토어에 다시 물어보는 간격 (홈에 올 때마다 묻지 않게).
  final Duration checkInterval;

  static const _versionKey = 'update_ask_version';
  static const _nextAskKey = 'update_next_ask';
  static const _nextRestartKey = 'update_next_restart_ask';

  bool _checking = false;
  DateTime? _nextCheck;

  /// 안내할 것이 있으면 띄운다. 홈이 보일 때마다 불러도 된다.
  ///
  /// [canShow]는 확인이 끝난 시점에 다시 묻는다 (그 사이 게임을 시작했으면 띄우지 않는다).
  /// [onStoreSheet]는 스토어의 업데이트 창을 부르기 직전에 불린다. 창이 뜨기까지 잠깐 걸리므로 그동안 입력을 막는 데 쓴다.
  /// [askRestart]는 다 받은 뒤 다시 시작할지 묻는 창.
  Future<void> run({
    required bool Function() canShow,
    required void Function() onStoreSheet,
    required Future<bool> Function() askRestart,
  }) async {
    if (_checking || !canShow() || !_due(_nextCheck, checkInterval)) return;
    _checking = true;
    final UpdateCheck result;
    try {
      result = await gate.check();
    } finally {
      _checking = false;
    }
    // 여기서 돌아가면 다음에 홈이 보일 때 바로 다시 확인한다
    if (!canShow() || result.status == UpdateStatus.downloading) return;
    _nextCheck = clock.now().add(checkInterval);

    switch (result.status) {
      case UpdateStatus.none || UpdateStatus.downloading:
        return;
      case UpdateStatus.available:
        final sameVersion = _prefs.getInt(_versionKey) == result.versionCode;
        if (sameVersion && !_due(_readTime(_nextAskKey), declineWait)) return;
        unawaited(_prefs.setInt(_versionKey, result.versionCode));
        _saveTime(_nextAskKey, declineWait);
        onStoreSheet();
        // 다 받을 때까지 기다리지 않는다. 받는 동안에도 게임을 할 수 있다
        unawaited(
          gate.download().then((downloaded) async {
            switch (downloaded) {
              case DownloadResult.done:
                _nextCheck = null;
                await run(canShow: canShow, onStoreSheet: onStoreSheet, askRestart: askRestart);
              case DownloadResult.failed:
                _saveTime(_nextAskKey, retryWait);
              case DownloadResult.declined:
                break;
            }
          }),
        );
      case UpdateStatus.downloaded:
        if (!_due(_readTime(_nextRestartKey), restartWait)) return;
        _saveTime(_nextRestartKey, restartWait);
        if (await askRestart()) gate.install();
    }
  }

  DateTime? _readTime(String key) {
    final ms = _prefs.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  void _saveTime(String key, Duration wait) =>
      unawaited(_prefs.setInt(key, clock.now().add(wait).millisecondsSinceEpoch));

  /// [next]가 됐는지. 남은 시간이 [wait]보다 길면 기기 시계를 뒤로 돌린 것이므로 된 것으로 본다 (영영 안 묻는 일이 없게).
  static bool _due(DateTime? next, Duration wait) {
    if (next == null) return true;
    final left = next.difference(clock.now());
    return left <= Duration.zero || left > wait;
  }
}
