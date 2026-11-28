import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 리뷰 요청 타이밍 관리. 다음 앱에서도 재사용.
///
/// 규칙: 기분 좋은 순간(좋은 결과 직후)에만, [minGames]판 이상 플레이한 뒤, 최대 [maxAsks]번, [cooldown] 간격.
/// 구글 플레이 자체도 표시 횟수를 제한하므로 호출해도 안 뜰 수 있다.
class ReviewPrompter {
  ReviewPrompter(this._prefs, {this.minGames = 3, this.maxAsks = 2, this.cooldown = const Duration(days: 14)});

  final SharedPreferences _prefs;
  final int minGames;
  final int maxAsks;
  final Duration cooldown;

  static const _countKey = 'review_ask_count';
  static const _lastKey = 'review_last_ask';

  Future<void> maybeAsk({required int gamesPlayed, required bool happyMoment}) async {
    if (!happyMoment || gamesPlayed < minGames) return;
    final count = _prefs.getInt(_countKey) ?? 0;
    if (count >= maxAsks) return;
    final last = _prefs.getInt(_lastKey);
    final now = DateTime.now();
    if (last != null && now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < cooldown) return;

    // 리뷰 창은 부가 기능이라 실패해도 조용히 넘어간다
    try {
      final review = InAppReview.instance;
      if (!await review.isAvailable()) return;
      await _prefs.setInt(_countKey, count + 1);
      await _prefs.setInt(_lastKey, now.millisecondsSinceEpoch);
      await review.requestReview();
    } catch (_) {}
  }
}
