import 'ad_gate.dart';

/// 광고 단위 ID와 광고 설정.
///
/// 값은 빌드할 때 `--dart-define-from-file=env/release.json`으로 넣는다 (app/env/release.example.json 참고).
/// 안 넣으면 **구글 공식 테스트 광고**가 나온다. 개발 중에는 반드시 테스트 광고를 쓸 것:
/// 실제 광고 ID로 직접 광고를 누르면 AdMob 계정이 정지될 수 있다.
abstract final class AdConfig {
  /// 구글이 공개한 테스트용 보상형 광고 단위 ID (수익 없음, 누구나 써도 안전)
  static const googleTestRewardedUnit = 'ca-app-pub-3940256099942544/5224354917';

  static const practiceReviveUnit = String.fromEnvironment(
    'ADMOB_REWARDED_PRACTICE_REVIVE',
    defaultValue: googleTestRewardedUnit,
  );

  static const dailyReviveUnit = String.fromEnvironment(
    'ADMOB_REWARDED_DAILY_REVIVE',
    defaultValue: googleTestRewardedUnit,
  );

  static const missedWordsUnit = String.fromEnvironment(
    'ADMOB_REWARDED_MISSED_WORDS',
    defaultValue: googleTestRewardedUnit,
  );

  static const streakShieldUnit = String.fromEnvironment(
    'ADMOB_REWARDED_STREAK_SHIELD',
    defaultValue: googleTestRewardedUnit,
  );

  /// 쉼표로 구분한 테스트 기기 ID. 실제 광고 ID로 개발 기기에서 확인할 때만 쓴다.
  /// (기기 ID는 앱을 실행하면 logcat에 "Use RequestConfiguration.Builder().setTestDeviceIds" 문구로 나온다)
  static const _testDeviceIds = String.fromEnvironment('ADMOB_TEST_DEVICE_IDS');

  static List<String> get testDeviceIds =>
      _testDeviceIds.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  /// 위치 이름 → 광고 단위 ID
  static const Map<String, String> unitIds = {
    AdPlacements.practiceRevive: practiceReviveUnit,
    AdPlacements.dailyRevive: dailyReviveUnit,
    AdPlacements.missedWordsAll: missedWordsUnit,
    AdPlacements.streakShield: streakShieldUnit,
  };

  /// 광고를 불러올 때까지 기다리는 최대 시간. 넘으면 "광고를 불러오지 못했어요"
  static const loadTimeout = Duration(seconds: 8);

  /// 불러온 광고를 버리는 시간. AdMob 보상형 광고는 불러온 지 약 1시간이 지나면 만료된다
  static const adMaxAge = Duration(minutes: 50);
}
