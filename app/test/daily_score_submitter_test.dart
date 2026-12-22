import 'dart:async';

import 'package:chosung_game/core/leaderboard/leaderboard_service.dart';
import 'package:chosung_game/game/daily_score_submitter.dart';
import 'package:chosung_game/game/records.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLeaderboard implements LeaderboardService {
  FakeLeaderboard({this.enabled = true, this.signedIn = true, this.signInResult = true, this.submitResult = true});

  @override
  bool enabled;
  bool signedIn;
  bool signInResult;
  bool submitResult;
  int signInCalls = 0;

  /// 정해 두면 signIn이 이 Future가 끝날 때까지 응답하지 않는다 (플러그인 응답 유실 흉내)
  Future<void>? signInHang;

  @override
  bool lastSignInFailed = false;
  final List<int> submitted = [];
  void Function()? onSignIn;

  @override
  Future<bool> isSignedIn() async => signedIn;

  @override
  Future<bool> signIn() async {
    signInCalls++;
    onSignIn?.call();
    final hang = signInHang;
    if (hang != null) await hang;
    if (signInResult) signedIn = true;
    return signInResult;
  }

  @override
  Future<bool> submitScore(int score) async {
    if (!submitResult) return false;
    submitted.add(score);
    return true;
  }

  @override
  Future<bool> showDaily() async => true;

  @override
  Future<MyRank?> loadMyDailyRank() async => null;

  @override
  Future<DailyRanking?> loadDailyRanking() async => null;
}

void main() {
  final today = DateTime.utc(2026, 12, 20);

  late Records records;

  setUp(() async {
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    records = Records(await SharedPreferences.getInstance());
    await records.saveDaily(today, DailyRecord(chosung: 'ㅈㅅ', words: ['자세', '장소', '주소']));
  });

  DailyScoreSubmitter make(FakeLeaderboard lb, {DateTime Function()? now, Duration? timeout}) => DailyScoreSubmitter(
    records: records,
    leaderboard: lb,
    gameDateNow: now ?? () => today,
    submitTimeout: timeout ?? const Duration(minutes: 3),
  );

  test('기록의 점수를 올리고, 올린 날은 다시 올리지 않는다', () async {
    final lb = FakeLeaderboard();
    final s = make(lb);
    expect(await s.flush(), isTrue);
    expect(lb.submitted, [3]);
    expect(records.isSubmitted(today), isTrue);

    expect(await s.flush(), isFalse);
    expect(await s.submit(today, score: 9), isFalse, reason: '하루 한 번');
    expect(lb.submitted, [3]);
  });

  test('게임이 끝난 점수를 직접 넘기면 그 점수를 올린다', () async {
    final lb = FakeLeaderboard();
    expect(await make(lb).submit(today, score: 12), isTrue);
    expect(lb.submitted, [12]);
  });

  test('랭킹이 꺼져 있으면 아무것도 하지 않는다', () async {
    final lb = FakeLeaderboard(enabled: false);
    expect(await make(lb).flush(), isFalse);
    expect(records.isSubmitted(today), isFalse);
  });

  test('다른 날의 점수는 올리지 않는다 (일간 랭킹이 초기화된 뒤라 다른 날 랭킹에 들어가 버림)', () async {
    final lb = FakeLeaderboard();
    final tomorrow = today.add(const Duration(days: 1));
    expect(await make(lb, now: () => tomorrow).submit(today, score: 5), isFalse);
    expect(lb.submitted, isEmpty);
    expect(records.isSubmitted(today), isFalse);
  });

  test('로그인이 안 돼 있으면 flush는 로그인 창을 띄우지 않고 기록을 그대로 둔다', () async {
    final lb = FakeLeaderboard(signedIn: false);
    expect(await make(lb).flush(), isFalse);
    expect(lb.signInCalls, 0);
    expect(records.isSubmitted(today), isFalse, reason: '나중에 다시 올릴 수 있게 남겨 둔다');
  });

  test('게임이 끝났을 때는 로그인을 시도하되, 앱을 켠 뒤 한 번만', () async {
    final lb = FakeLeaderboard(signedIn: false, signInResult: false);
    final s = make(lb);
    expect(await s.submit(today, score: 4, signInIfNeeded: true), isFalse);
    expect(await s.submit(today, score: 4, signInIfNeeded: true), isFalse);
    expect(lb.signInCalls, 1, reason: '거절한 사용자를 계속 귀찮게 하지 않는다');
  });

  test('로그인에 성공하면 점수를 올린다', () async {
    final lb = FakeLeaderboard(signedIn: false);
    expect(await make(lb).submit(today, score: 7, signInIfNeeded: true), isTrue);
    expect(lb.submitted, [7]);
  });

  test('점수 제출이 실패하면 올린 것으로 표시하지 않는다 (다음에 다시 시도)', () async {
    final lb = FakeLeaderboard(submitResult: false);
    final s = make(lb);
    expect(await s.flush(), isFalse);
    expect(records.isSubmitted(today), isFalse);

    lb.submitResult = true;
    expect(await s.flush(), isTrue);
    expect(lb.submitted, [3]);
  });

  test('로그인 창을 보는 사이 날짜가 바뀌면 올리지 않는다', () async {
    var now = today;
    final lb = FakeLeaderboard(signedIn: false)..onSignIn = () => now = today.add(const Duration(days: 1));
    expect(await make(lb, now: () => now).submit(today, score: 6, signInIfNeeded: true), isFalse);
    expect(lb.submitted, isEmpty);
  });

  test('기록이 없으면 올릴 게 없다', () async {
    final lb = FakeLeaderboard();
    final noRecordDay = DateTime.utc(2026, 12, 21);
    expect(await make(lb, now: () => noRecordDay).flush(), isFalse);
  });

  test('오래된 날짜 기록은 지우고 최근 기록은 남긴다', () async {
    final old = DateTime.utc(2026, 9, 1);
    await records.saveDaily(old, DailyRecord(chosung: 'ㄱㅅ', words: ['감사']));
    await records.markSubmitted(old);
    // 스트릭 저장값이 날짜 키로 오해되어 지워지지 않는지도 확인
    final yesterday = today.subtract(const Duration(days: 1));
    await records.startDaily(yesterday, 'ㄱㅅ');

    await records.pruneOldDaily(today, keepDays: 60);

    expect(records.dailyFor(old), isNull);
    expect(records.isSubmitted(old), isFalse);
    expect(records.dailyFor(today), isNotNull);
    expect(records.dailyFor(yesterday), isNotNull);
    expect(records.currentStreak(today), 1);
  });

  test('올리는 중에 다시 부르면 새로 올리지 않고 같은 결과를 기다린다 (랭킹 버튼이 점수 반영 뒤에 열리도록)', () async {
    final lb = FakeLeaderboard(signedIn: false);
    final sub = make(lb);
    final first = sub.submit(today, signInIfNeeded: true); // 로그인 창을 띄우는 중
    final second = sub.flush(); // 그사이 랭킹 버튼
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(lb.submitted, [3]);
    expect(lb.signInCalls, 1);
  });

  test('로그인 응답이 끝내 오지 않아도 시간이 지나면 풀려서, 다음 제출과 랭킹 버튼이 막히지 않는다', () async {
    final lb = FakeLeaderboard(signedIn: false)..signInHang = Completer<void>().future; // 영원히 응답 없음
    final sub = make(lb, timeout: const Duration(milliseconds: 50));
    expect(await sub.submit(today, signInIfNeeded: true), isFalse);
    expect(sub.lastSubmitShowedSignIn, isTrue);

    // 막혀 있지 않으면 다음 호출은 새로 실행된다 (로그인 상태가 되면 바로 올라간다)
    lb
      ..signInHang = null
      ..signedIn = true;
    expect(await sub.flush(), isTrue);
    expect(lb.submitted, [3]);
  });
}
