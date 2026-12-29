import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱 공통 설정 (다음 앱에서도 재사용).
class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs) : _sound = _prefs.getBool(_soundKey) ?? true, _haptics = _prefs.getBool(_hapticsKey) ?? true;

  final SharedPreferences _prefs;

  static const _soundKey = 'settings_sound';
  static const _hapticsKey = 'settings_haptics';

  static Future<AppSettings> load() async => AppSettings(await SharedPreferences.getInstance());

  bool _sound;
  bool _haptics;

  bool get sound => _sound;
  bool get haptics => _haptics;

  set sound(bool v) {
    _sound = v;
    _prefs.setBool(_soundKey, v);
    notifyListeners();
  }

  set haptics(bool v) {
    _haptics = v;
    _prefs.setBool(_hapticsKey, v);
    notifyListeners();
  }

  static const _usageLogKey = 'settings_usage_log';

  /// 사용 기록 보내기 (설정 화면의 스위치).
  bool get usageLog => _prefs.getBool(_usageLogKey) ?? true;

  set usageLog(bool v) {
    _prefs.setBool(_usageLogKey, v);
    notifyListeners();
  }

  static const _howToSeenKey = 'onboarding_how_to_seen';

  /// 첫 실행 안내(게임 방법)를 이미 봤는지.
  bool get howToSeen => _prefs.getBool(_howToSeenKey) ?? false;

  Future<void> markHowToSeen() => _prefs.setBool(_howToSeenKey, true);
}
