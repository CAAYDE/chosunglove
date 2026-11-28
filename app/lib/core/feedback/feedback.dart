import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../settings/app_settings.dart';

/// 효과음 종류. 파일은 assets/sounds/[이름].ogg (Kenney Interface Sounds, CC0).
enum Sfx { tap, correct, wrong, soft, countdown, start, tick, end }

/// 햅틱과 효과음 피드백 (설정 반영). 다음 앱에서도 재사용.
///
/// 효과음마다 저지연(lowLatency) 플레이어를 하나씩 미리 만들어 둔다.
/// 같은 소리가 연달아 나면 앞 소리를 끊고 새로 재생한다.
class Fx {
  /// 바로 만들어지고, 효과음은 뒤에서 불러온다.
  /// (효과음 하나 불러오는 데 기기에 따라 0.4초 정도 걸려서, 기다리면 앱 시작이 몇 초 늦어진다)
  /// [loadSounds]가 false면 효과음을 불러오지 않는다 (오디오 장치가 없는 테스트와 스크린샷 생성용).
  Fx(this._settings, {bool loadSounds = true}) {
    if (loadSounds) _loadInBackground();
  }

  final AppSettings _settings;
  final Map<Sfx, AudioPlayer> _players = {};

  Future<void> _loadInBackground() async {
    try {
      // 다른 앱의 음악을 멈추지 않고 섞어서 재생
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
      );
      // 자주 쓰는 소리부터 (enum 순서)
      for (final s in Sfx.values) {
        final p = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setSource(AssetSource('sounds/${s.name}.ogg'));
        _players[s] = p;
      }
    } catch (e) {
      // 효과음을 못 불러와도 게임은 계속 (진동만 동작)
      if (kDebugMode) debugPrint('효과음 로드 실패: $e');
    }
  }

  void _play(Sfx s) {
    if (!_settings.sound) return;
    final p = _players[s];
    if (p == null) return;
    p.stop().then((_) => p.resume()).catchError((_) {});
  }

  /// 버튼 등 가벼운 탭.
  void tap() {
    if (_settings.haptics) HapticFeedback.selectionClick();
    _play(Sfx.tap);
  }

  /// 정답.
  void success() {
    if (_settings.haptics) HapticFeedback.lightImpact();
    _play(Sfx.correct);
  }

  /// 벌칙 없는 실수 (오타, 중복 등).
  void soft() {
    if (_settings.haptics) HapticFeedback.selectionClick();
    _play(Sfx.soft);
  }

  /// 오답 (목숨 감소).
  void error() {
    if (_settings.haptics) HapticFeedback.heavyImpact();
    _play(Sfx.wrong);
  }

  /// 시작 전 카운트다운 3, 2, 1.
  void countdown() {
    if (_settings.haptics) HapticFeedback.selectionClick();
    _play(Sfx.countdown);
  }

  /// 카운트다운 끝, 게임 시작.
  void start() {
    if (_settings.haptics) HapticFeedback.mediumImpact();
    _play(Sfx.start);
  }

  /// 마지막 몇 초 동안 매초.
  void tick() {
    if (_settings.haptics) HapticFeedback.selectionClick();
    _play(Sfx.tick);
  }

  /// 게임 종료.
  void big() {
    if (_settings.haptics) HapticFeedback.mediumImpact();
    _play(Sfx.end);
  }
}
