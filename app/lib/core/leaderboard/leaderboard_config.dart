/// 랭킹 설정. 값은 빌드할 때 `--dart-define-from-file=env/release.json`으로 넣는다.
/// 안 넣으면 랭킹 기능이 꺼진다 (버튼이 비활성화되고, 게임은 그대로 동작).
abstract final class LeaderboardConfig {
  /// Play Console > Play 게임즈 서비스 > 리더보드에서 만든 "오늘의 초성" 리더보드 ID (CgkI로 시작)
  static const dailyLeaderboardId = String.fromEnvironment('PGS_LEADERBOARD_DAILY');
}
