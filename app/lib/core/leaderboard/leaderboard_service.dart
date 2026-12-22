import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:games_services/games_services.dart';

/// 내 오늘의 순위.
class MyRank {
  const MyRank({required this.rank, required this.score});

  final int rank;
  final int score;
}

/// 랭킹 화면의 한 줄.
class RankEntry {
  const RankEntry({required this.rank, required this.name, required this.score, this.isMe = false});

  final int rank;
  final String name;
  final int score;
  final bool isMe;
}

/// 오늘의 랭킹: 상위권과 나.
class DailyRanking {
  const DailyRanking({required this.top, this.me});

  final List<RankEntry> top;

  /// 내 순위. 오늘 점수가 없거나 프로필이 비공개면 null.
  final RankEntry? me;
}

/// 랭킹(리더보드) 관문. 다음 앱에서도 재사용.
///
/// 앱 코드는 이 인터페이스만 안다. 실제 구현은 Play 게임즈 서비스, 설정이 없는 환경은 [NoLeaderboardService].
/// 모든 메서드는 예외를 던지지 않고, 실패하면 false나 null을 돌려준다 (랭킹이 안 돼도 게임은 계속된다).
abstract class LeaderboardService {
  /// 랭킹을 쓸 수 있게 설정돼 있는지 (리더보드 ID가 있고 안드로이드).
  bool get enabled;

  /// 이미 로그인돼 있는지. 로그인 창을 띄우지 않는다.
  Future<bool> isSignedIn();

  /// 로그인한다. 필요하면 Play 게임즈 로그인 창이 뜬다. 겹쳐 불러도 창은 한 번만 뜬다.
  Future<bool> signIn();

  /// 이번 실행에서 마지막 로그인 시도가 실패했는지. 실패가 반복될 때 창을 바로 다시 띄우지 않으려고 쓴다.
  bool get lastSignInFailed;

  /// 점수를 올린다. 성공하면 true. 로그인이 안 돼 있으면 false (로그인 창은 띄우지 않는다).
  Future<bool> submitScore(int score);

  /// 오늘의 랭킹 화면을 연다. 로그인은 부르는 쪽이 먼저 확인한다 (여기서 로그인 창을 띄우지 않는다).
  Future<bool> showDaily();

  /// 내 오늘 순위. 점수가 없거나 로그인이 안 돼 있으면 null.
  Future<MyRank?> loadMyDailyRank();

  /// 앱 안의 랭킹 화면에 그릴 오늘의 상위권과 내 순위. 불러오지 못하면 null (기록이 없으면 빈 목록).
  Future<DailyRanking?> loadDailyRanking();
}

/// 랭킹을 쓰지 않는 환경(테스트, 웹 미리보기, ID 미설정)용.
class NoLeaderboardService implements LeaderboardService {
  const NoLeaderboardService();

  @override
  bool get enabled => false;

  @override
  Future<bool> isSignedIn() async => false;

  @override
  Future<bool> signIn() async => false;

  @override
  bool get lastSignInFailed => false;

  @override
  Future<bool> submitScore(int score) async => false;

  @override
  Future<bool> showDaily() async => false;

  @override
  Future<MyRank?> loadMyDailyRank() async => null;

  @override
  Future<DailyRanking?> loadDailyRanking() async => null;
}

/// Play 게임즈 서비스 리더보드 구현.
///
/// 리더보드는 Play Console에서 만들고 ID를 `--dart-define=PGS_LEADERBOARD_DAILY=...`로 넣는다.
/// 일간 순위는 한국 시간 오후 4시(UTC-7 자정)에 초기화되고, 오늘의 초성도 같은 시각에 바뀐다.
///
/// 플러그인(games_services 5.3.0)의 주의점과 대응
/// - 네이티브 signIn은 응답 칸이 하나라서, 두 번 겹쳐 부르면 앞 호출은 영원히 응답을 못 받는다
///   → [signIn]은 한 번에 하나만 실행하고 겹친 호출은 같은 결과를 기다린다.
/// - 응답이 끝내 오지 않는 경우가 있다(아바타 이미지 로드 콜백 유실 등) → 모든 네이티브 호출에 시간 제한.
/// - 실패 이유가 오류 메시지로만 나온다 → 릴리스에서도 logcat(flutter 태그)에 코드와 메시지를 남긴다.
///   (개인정보는 없다. 테스터들 폰에서 USB로 원인을 볼 수 있게)
class PlayGamesLeaderboardService implements LeaderboardService {
  PlayGamesLeaderboardService({required this.leaderboardId});

  final String leaderboardId;

  static const _checkTimeout = Duration(seconds: 15);
  static const _signInTimeout = Duration(minutes: 2);
  static const _submitTimeout = Duration(seconds: 15);
  static const _loadTimeout = Duration(seconds: 10);

  Future<bool>? _signingIn;

  @override
  bool lastSignInFailed = false;

  @override
  bool get enabled => leaderboardId.isNotEmpty;

  static void _log(String message) => debugPrint('[랭킹] $message');

  /// 플러그인의 GameAuth.isSignedIn은 시간 초과 때 구독을 풀지 않아서, 같은 방식으로 직접 구현하고 항상 구독을 푼다.
  @override
  Future<bool> isSignedIn() async {
    if (!enabled) return false;
    final completer = Completer<bool>();
    StreamSubscription<PlayerData?>? sub;
    try {
      sub = GameAuth.player.listen(
        (player) {
          if (!completer.isCompleted) completer.complete(player != null);
        },
        onError: (Object _) {
          if (!completer.isCompleted) completer.complete(false);
        },
      );
      return await completer.future.timeout(
        _checkTimeout,
        onTimeout: () {
          _log('로그인 상태 확인 시간 초과');
          return false;
        },
      );
    } catch (e) {
      _log('로그인 상태 확인 실패: $e');
      return false;
    } finally {
      await sub?.cancel();
    }
  }

  @override
  Future<bool> signIn() {
    if (!enabled) return Future.value(false);
    final running = _signingIn;
    if (running != null) return running;
    final future = _doSignIn();
    _signingIn = future;
    future.whenComplete(() {
      if (identical(_signingIn, future)) _signingIn = null;
    }).ignore();
    return future;
  }

  Future<bool> _doSignIn() async {
    try {
      await GameAuth.signIn().timeout(_signInTimeout);
      // 예외 없이 끝났으면 네이티브 쪽이 이미 인증과 플레이어 정보를 확인한 것이다
      lastSignInFailed = false;
      return true;
    } on TimeoutException {
      // 로그인 창은 끝났는데 응답만 사라진 경우가 있어서 상태를 한 번 확인한다
      final ok = await isSignedIn();
      _log('로그인 응답 시간 초과, 현재 로그인 상태: $ok');
      lastSignInFailed = !ok;
      return ok;
    } on PlatformException catch (e) {
      // code가 failed_to_authenticate이고 message가 비어 있으면 서버가 거부한 것
      // (테스터가 아님, OAuth 동의 화면 테스트 상태, 사용자가 취소 등. 진짜 이유는 GMS 로그 태그 Games에 있다)
      _log('로그인 실패: code=${e.code} message=${e.message}');
      lastSignInFailed = true;
      return false;
    } catch (e) {
      _log('로그인 실패: $e');
      lastSignInFailed = true;
      return false;
    }
  }

  /// 로그인이 안 돼 있으면 플러그인 호출이 실패해서 false가 된다 (확인 왕복을 따로 하지 않는다).
  @override
  Future<bool> submitScore(int score) async {
    if (!enabled || score < 0) return false;
    try {
      await Leaderboards.submitScore(
        score: Score(androidLeaderboardID: leaderboardId, value: score),
      ).timeout(_submitTimeout);
      return true;
    } catch (e) {
      _log('점수 제출 실패: $e');
      return false;
    }
  }

  /// 로그인은 부르는 쪽(openRanking)이 먼저 확인한다. 여기서 다시 로그인 창을 띄우지 않는다.
  @override
  Future<bool> showDaily() async {
    if (!enabled) return false;
    try {
      await Leaderboards.showLeaderboards(
        androidLeaderboardID: leaderboardId,
        timeScope: TimeScope.today,
        playerScope: PlayerScope.global,
      ).timeout(_loadTimeout);
      return true;
    } catch (e) {
      _log('랭킹 화면 열기 실패: $e');
      return false;
    }
  }

  @override
  Future<MyRank?> loadMyDailyRank() async {
    final mine = await _loadMine();
    return mine == null ? null : MyRank(rank: mine.rank, score: mine.rawScore);
  }

  /// 상위권은 Play 게임즈가 한 번에 주는 최대 25명까지.
  @override
  Future<DailyRanking?> loadDailyRanking() async {
    if (!enabled) return null;
    final mineFuture = _loadMine();
    try {
      final top = await Leaderboards.loadLeaderboardScores(
        androidLeaderboardID: leaderboardId,
        scope: PlayerScope.global,
        timeScope: TimeScope.today,
        forceRefresh: true,
        maxResults: 25,
      ).timeout(_loadTimeout);
      if (top == null) return null;
      return buildDailyRanking(top, await mineFuture);
    } catch (e) {
      _log('랭킹 목록 불러오기 실패: $e');
      return null;
    }
  }

  /// 목록에서 나를 찾아 표시한다. 테스트에서도 쓰기 위해 공개.
  static DailyRanking buildDailyRanking(List<LeaderboardScoreData> top, LeaderboardScoreData? mine) {
    // 상대가 아니라 내 정보라도 ID가 비어 올 수 있어서, 그때는 순위와 이름과 점수로 맞춰 본다
    bool isMe(LeaderboardScoreData s) {
      if (mine == null) return false;
      final (a, b) = (s.scoreHolder.playerID, mine.scoreHolder.playerID);
      if (a != null && b != null) return a == b;
      return s.rank == mine.rank &&
          s.rawScore == mine.rawScore &&
          s.scoreHolder.displayName == mine.scoreHolder.displayName;
    }

    RankEntry entry(LeaderboardScoreData s, {required bool me}) =>
        RankEntry(rank: s.rank, name: s.scoreHolder.displayName, score: s.rawScore, isMe: me);

    return DailyRanking(
      top: [for (final s in top) entry(s, me: isMe(s))],
      me: mine == null ? null : entry(mine, me: true),
    );
  }

  /// 내 오늘 기록. 없거나 불러오지 못하면 null.
  Future<LeaderboardScoreData?> _loadMine() async {
    if (!enabled) return null;
    try {
      final data = await Leaderboards.getPlayerScoreObject(
        androidLeaderboardID: leaderboardId,
        scope: PlayerScope.global,
        timeScope: TimeScope.today,
      ).timeout(_loadTimeout);
      if (data == null || data.rank <= 0) return null;
      return data;
    } catch (e) {
      _log('순위 불러오기 실패: $e');
      return null;
    }
  }
}
