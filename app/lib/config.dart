/// 앱별 설정값. 이름, 링크가 확정되면 여기만 바꾸면 된다.
abstract final class AppConfig {
  /// 앱 안에서 쓰는 짧은 이름 (홈 화면 제목, 공유 문구). 바꾸면 AndroidManifest.xml의 label도 같이.
  static const appName = '초성퀴즈';

  /// 플레이 스토어 등록 제목 (30자 이내). 앱 코드에서는 안 쓰고 기록용.
  static const storeTitle = '초성퀴즈 - 단어를 맞혀봐!';

  /// 패키지 ID: com.chosunglove.chosungquiz (android/app/build.gradle.kts). 첫 업로드 후 변경 불가.

  /// 문의용 이메일 (스토어 등록 정보, 개인정보처리방침과 같은 주소)
  static const contactEmail = 'cayde.app@gmail.com';

  /// 개인정보처리방침 URL (스토어 등록 필수). 원본은 docs/privacy/privacy-policy.html,
  /// 게시는 GitHub 저장소 CAAYDE/app-policies (c:\word_game\site). 주소는 바꾸지 않는다.
  static const privacyPolicyUrl = 'https://caayde.github.io/app-policies/chosung-quiz/privacy-policy.html';

  static const gameDuration = Duration(seconds: 60);
  static const maxLives = 3;

  /// 연습 부활 때 더해 주는 시간. 오늘의 초성 부활은 시간을 더하지 않는다
  /// (시간을 주면 일부러 목숨을 다 잃고 부활하는 쪽이 랭킹에서 유리해진다).
  static const practiceReviveBonus = Duration(seconds: 30);

  /// 오늘의 초성 부활을 권하는 최소 남은 시간. 이보다 적으면 광고를 볼 가치가 없다.
  static const dailyReviveMinRemaining = Duration(seconds: 10);

  /// 결과 화면 "놓친 단어"에서 광고 없이 보여줄 수.
  static const freeMissedWords = 5;

  /// 보상형 광고를 본 뒤 펼쳐서 보여줄 놓친 단어 수 (무작위로 섞은 목록의 앞쪽부터).
  static const unlockedMissedWords = 20;
}
