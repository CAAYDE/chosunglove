/// 보상형 광고 결과.
enum AdResult {
  /// 끝까지 보고 보상을 받음
  earned,

  /// 중간에 닫음 (보상 없음)
  dismissed,

  /// 광고를 준비하지 못함 (오프라인, 재고 없음, 동의 거부 등). 보상 없음
  unavailable,
}

/// 보상형 광고 관문. 다음 앱에서도 재사용.
///
/// 앱 코드는 이 인터페이스만 안다. 실제 광고는 [RewardedAdGate], 광고 없는 환경은 [NoAdGate].
abstract class AdGate {
  /// 광고를 보여주고 결과를 돌려준다. [placement]는 [AdPlacements]의 값.
  ///
  /// [onAdReady]는 광고가 불러와져서 화면에 띄우기 직전에 한 번 불린다
  /// (그 전까지 "불러오는 중" 표시를 보여주기 위함).
  Future<AdResult> showRewarded(String placement, {void Function()? onAdReady});

  /// 앱을 켠 뒤 광고 SDK를 준비한다 (이용자 동의 확인, 초기화). 광고를 불러오지는 않는다.
  /// 여러 번 불러도 한 번만 실행된다.
  void warmUp();

  /// 곧 보여줄 가능성이 높은 광고를 미리 불러둔다 (실패해도 조용히 넘어감).
  /// 광고는 불러오기만 하고 안 보여주면 노출률이 떨어지므로, 보여줄 가능성이 높은 순간에만 부른다.
  void preload(String placement);

  /// 광고 개인정보 설정(동의 관리)을 다시 열어야 하는 지역인지 (EEA, 영국 등). 한국에서는 보통 false.
  Future<bool> privacyOptionsRequired();

  /// 광고 개인정보 설정 화면을 연다.
  Future<void> showPrivacyOptions();
}

/// 광고를 쓰지 않는 환경(테스트, 웹 미리보기, 미지원 플랫폼)용. 항상 보상을 지급한다.
class NoAdGate implements AdGate {
  const NoAdGate();

  @override
  Future<AdResult> showRewarded(String placement, {void Function()? onAdReady}) async => AdResult.earned;

  @override
  void warmUp() {}

  @override
  void preload(String placement) {}

  @override
  Future<bool> privacyOptionsRequired() async => false;

  @override
  Future<void> showPrivacyOptions() async {}
}

/// 광고 위치 이름 (한곳에서 관리).
abstract final class AdPlacements {
  static const practiceRevive = 'practice_revive';
  static const dailyRevive = 'daily_revive';
  static const missedWordsAll = 'missed_words_all';
  static const streakShield = 'streak_shield';

  static const all = [practiceRevive, dailyRevive, missedWordsAll, streakShield];
}
