import '../core/leaderboard/leaderboard_service.dart';
import 'daily_schedule.dart';
import 'records.dart';

/// 오늘의 초성 점수를 랭킹에 올리는 규칙을 한곳에 모았다.
///
/// - 하루에 한 번만 올린다 (올렸으면 [Records.isSubmitted]로 기억).
/// - **게임을 한 날과 지금 날짜가 같을 때만** 올린다. 일간 랭킹은 한국 시간 오후 4시에 초기화되므로,
///   날짜가 지난 점수를 늦게 올리면 다른 날의 랭킹에 들어가 버린다. 지난 점수는 기기에만 남는다.
/// - 로그인 창은 앱을 켠 뒤 한 번만 띄운다 ([signInIfNeeded]를 켠 호출에서만, 이미 한 번 시도했으면 건너뜀).
class DailyScoreSubmitter {
  DailyScoreSubmitter({
    required this.records,
    required this.leaderboard,
    DateTime Function()? gameDateNow,
    this.submitTimeout = const Duration(minutes: 3),
  }) : _gameDateNow = gameDateNow ?? DailySchedule.gameDate;

  final Records records;
  final LeaderboardService leaderboard;
  final DateTime Function() _gameDateNow;

  bool _promptedSignIn = false;

  /// 진행 중인 제출. 그사이 들어온 호출은 새로 올리지 않고 이 결과를 함께 기다린다
  /// (결과 화면이 점수를 올리는 중에 랭킹 버튼을 누르면, 올라간 뒤에 랭킹이 열리도록).
  Future<bool>? _inFlight;

  /// 제출 한 번의 최대 시간. 플러그인 응답이 끝내 오지 않아도 [_inFlight]가 반드시 비워지게 한다
  /// (안 비워지면 그 실행 내내 랭킹 버튼이 반응하지 않는다). 로그인 창을 보는 시간까지 넉넉히 잡는다.
  final Duration submitTimeout;

  /// 마지막 제출에서 로그인 창을 띄웠는지. 결과 화면이 그 직후 리뷰 요청 창을 겹쳐 띄우지 않으려고 쓴다.
  bool lastSubmitShowedSignIn = false;

  /// [gameDate]에 한 게임의 점수를 올린다. [score]가 없으면 저장된 기록의 점수를 쓴다.
  /// 올렸으면 true.
  Future<bool> submit(DateTime gameDate, {int? score, bool signInIfNeeded = false}) {
    final running = _inFlight;
    if (running != null) return running;
    if (!leaderboard.enabled) return Future.value(false);
    lastSubmitShowedSignIn = false;
    final future = _submit(
      gameDate,
      score: score,
      signInIfNeeded: signInIfNeeded,
    ).timeout(submitTimeout, onTimeout: () => false);
    _inFlight = future;
    // _submit이 바로 끝나더라도 위 대입 뒤에 지워지도록 whenComplete로 정리한다
    future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    }).ignore();
    return future;
  }

  Future<bool> _submit(DateTime gameDate, {int? score, required bool signInIfNeeded}) async {
    if (gameDate != _gameDateNow()) return false;
    if (records.isSubmitted(gameDate)) return false;
    final value = score ?? records.dailyFor(gameDate)?.score;
    if (value == null) return false;

    if (!await leaderboard.isSignedIn()) {
      if (!signInIfNeeded || _promptedSignIn) return false;
      _promptedSignIn = true;
      lastSubmitShowedSignIn = true;
      if (!await leaderboard.signIn()) return false;
    }
    // 로그인 창을 보는 사이 날짜가 바뀌었을 수 있다
    if (gameDate != _gameDateNow()) return false;
    if (!await leaderboard.submitScore(value)) return false;
    await records.markSubmitted(gameDate);
    return true;
  }

  /// 오늘 기록이 있는데 아직 못 올렸다면 올린다 (앱을 켤 때, 랭킹을 열기 전).
  /// 이미 로그인돼 있을 때만 올리고, 로그인 창은 띄우지 않는다.
  Future<bool> flush() => submit(_gameDateNow());
}
