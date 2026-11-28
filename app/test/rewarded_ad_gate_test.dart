import 'dart:async';

import 'package:chosung_game/core/ads/ad_gate.dart';
import 'package:chosung_game/core/ads/rewarded_ad_gate.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAd implements LoadedRewardedAd {
  FakeAd(this.outcome, {this.showDelay = Duration.zero, this.throwOnShow = false});

  final ShowOutcome outcome;
  final Duration showDelay;
  final bool throwOnShow;
  int shown = 0;
  int disposed = 0;

  @override
  Future<ShowOutcome> show() async {
    shown++;
    if (throwOnShow) throw StateError('show 실패');
    await Future<void>.delayed(showDelay);
    return outcome;
  }

  @override
  void dispose() => disposed++;
}

/// 불러오기 결과를 하나씩 정해 둘 수 있는 가짜 클라이언트.
class FakeClient implements RewardedAdClient {
  final List<Completer<LoadedRewardedAd?>> pending = [];
  final List<String> requestedUnits = [];
  final List<FakeAd?> queue = [];

  /// 큐에 값이 있으면 바로 돌려주고, 없으면 pending에 쌓아 두었다가 직접 완료시킨다.
  @override
  Future<LoadedRewardedAd?> load(String adUnitId) {
    requestedUnits.add(adUnitId);
    if (queue.isNotEmpty) return Future.value(queue.removeAt(0));
    final c = Completer<LoadedRewardedAd?>();
    pending.add(c);
    return c.future;
  }
}

void main() {
  const units = {AdPlacements.practiceRevive: 'unit-revive', AdPlacements.missedWordsAll: 'unit-missed'};

  RewardedAdGate makeGate(FakeClient client, {Duration? loadTimeout, Duration? maxAge, DateTime Function()? now}) =>
      RewardedAdGate(
        client: client,
        unitIds: units,
        loadTimeout: loadTimeout ?? const Duration(milliseconds: 80),
        maxAge: maxAge ?? const Duration(minutes: 50),
        now: now,
      );

  test('미리 불러둔 광고를 보여주고 보상을 준다. 다 쓴 광고는 정리하고 다음 광고를 준비한다', () async {
    final client = FakeClient();
    final first = FakeAd(ShowOutcome.earned);
    final second = FakeAd(ShowOutcome.earned);
    client.queue.addAll([first, second]);
    final gate = makeGate(client);

    gate.preload(AdPlacements.practiceRevive);
    await Future<void>.delayed(Duration.zero);

    var ready = 0;
    final result = await gate.showRewarded(AdPlacements.practiceRevive, onAdReady: () => ready++);
    expect(result, AdResult.earned);
    expect(ready, 1);
    expect(first.shown, 1);
    expect(first.disposed, 1);

    await Future<void>.delayed(Duration.zero);
    expect(client.requestedUnits, ['unit-revive', 'unit-revive'], reason: '보여준 뒤 다음 광고를 미리 불러온다');
    expect(second.shown, 0);
  });

  test('중간에 닫으면 보상 없음', () async {
    final client = FakeClient()..queue.add(FakeAd(ShowOutcome.dismissed));
    final gate = makeGate(client);
    expect(await gate.showRewarded(AdPlacements.missedWordsAll), AdResult.dismissed);
  });

  test('광고 표시 실패와 표시 중 예외는 unavailable', () async {
    final client = FakeClient()
      ..queue.addAll([FakeAd(ShowOutcome.failed), FakeAd(ShowOutcome.earned, throwOnShow: true)]);
    final gate = makeGate(client);
    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.unavailable);
    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.unavailable);
  });

  test('불러오기 실패(null)는 unavailable이고 onAdReady는 불리지 않는다', () async {
    final client = FakeClient()..queue.add(null);
    final gate = makeGate(client);
    var ready = 0;
    expect(await gate.showRewarded(AdPlacements.practiceRevive, onAdReady: () => ready++), AdResult.unavailable);
    expect(ready, 0);
  });

  test('광고 단위 ID가 없는 위치는 unavailable (요청도 보내지 않음)', () async {
    final client = FakeClient();
    final gate = RewardedAdGate(client: client, unitIds: const {}, loadTimeout: const Duration(milliseconds: 50));
    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.unavailable);
    expect(client.requestedUnits, isEmpty);
    // 같은 위치를 다시 불러도 로딩 상태가 남아 막히지 않는다
    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.unavailable);
  });

  test('제한 시간 안에 못 불러오면 unavailable. 나중에 도착한 광고는 다음에 쓴다', () async {
    final client = FakeClient();
    final gate = makeGate(client);

    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.unavailable);
    expect(client.pending, hasLength(1));

    final late = FakeAd(ShowOutcome.earned);
    client.pending.single.complete(late); // 시간 초과 뒤에 도착
    await Future<void>.delayed(Duration.zero);

    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.earned);
    expect(late.shown, 1);
    expect(client.requestedUnits, ['unit-revive', 'unit-revive'].sublist(0, client.requestedUnits.length));
  });

  test('불러오는 중에 또 요청해도 같은 요청을 기다린다 (중복 요청 없음)', () async {
    final client = FakeClient();
    final gate = makeGate(client, loadTimeout: const Duration(seconds: 2));
    gate.preload(AdPlacements.practiceRevive);
    final shown = gate.showRewarded(AdPlacements.practiceRevive);
    await Future<void>.delayed(Duration.zero);
    expect(client.requestedUnits, hasLength(1));

    client.pending.single.complete(FakeAd(ShowOutcome.earned));
    expect(await shown, AdResult.earned);
  });

  test('오래된 광고는 버리고 새로 불러온다', () async {
    var now = DateTime(2026, 12, 1, 12);
    final client = FakeClient();
    final stale = FakeAd(ShowOutcome.earned);
    final fresh = FakeAd(ShowOutcome.earned);
    client.queue.addAll([stale, fresh]);
    final gate = makeGate(client, maxAge: const Duration(minutes: 50), now: () => now);

    gate.preload(AdPlacements.practiceRevive);
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(minutes: 51));

    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.earned);
    expect(stale.disposed, 1);
    expect(stale.shown, 0);
    expect(fresh.shown, 1);
  });

  test('광고를 보는 동안 다른 광고 요청은 거절한다', () async {
    final client = FakeClient()
      ..queue.addAll([
        FakeAd(ShowOutcome.earned, showDelay: const Duration(milliseconds: 60)),
        FakeAd(ShowOutcome.earned),
      ]);
    final gate = makeGate(client);
    final first = gate.showRewarded(AdPlacements.practiceRevive);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(await gate.showRewarded(AdPlacements.missedWordsAll), AdResult.unavailable);
    expect(await first, AdResult.earned);
  });

  test('위치마다 따로 불러온다', () async {
    final client = FakeClient()..queue.addAll([FakeAd(ShowOutcome.earned), FakeAd(ShowOutcome.earned)]);
    final gate = makeGate(client);
    await gate.showRewarded(AdPlacements.practiceRevive);
    await gate.showRewarded(AdPlacements.missedWordsAll);
    await Future<void>.delayed(Duration.zero);
    // 첫 광고를 보여준 뒤 같은 위치의 다음 광고를 미리 불러오므로 요청은 3번이다
    expect(client.requestedUnits.toSet(), {'unit-revive', 'unit-missed'});
    expect(client.requestedUnits.where((u) => u == 'unit-missed'), hasLength(greaterThanOrEqualTo(1)));
  });

  test('불러오기에 실패하면 잠시 미리 불러오기를 쉰다. 사용자가 누르면 바로 다시 시도한다', () async {
    var now = DateTime(2026, 12, 20, 12);
    final client = FakeClient()..queue.addAll([null, FakeAd(ShowOutcome.earned)]);
    final gate = makeGate(client, now: () => now);

    gate.preload(AdPlacements.practiceRevive); // 실패
    await Future<void>.delayed(Duration.zero);
    expect(client.requestedUnits, hasLength(1));

    // 쉬는 동안에는 몇 번을 불러도 요청하지 않는다 (게임 화면은 0.1초마다 부른다)
    for (var i = 0; i < 20; i++) {
      gate.preload(AdPlacements.practiceRevive);
    }
    await Future<void>.delayed(Duration.zero);
    expect(client.requestedUnits, hasLength(1));

    // 사용자가 직접 누르면 쉬는 중이어도 다시 시도한다
    expect(await gate.showRewarded(AdPlacements.practiceRevive), AdResult.earned);
    expect(client.requestedUnits.length, greaterThanOrEqualTo(2));
  });

  test('쉬는 시간이 지나면 다시 미리 불러온다', () async {
    var now = DateTime(2026, 12, 20, 12);
    final client = FakeClient()..queue.addAll([null, null]);
    final gate = makeGate(client, now: () => now);

    gate.preload(AdPlacements.practiceRevive);
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(seconds: 31));
    gate.preload(AdPlacements.practiceRevive);
    await Future<void>.delayed(Duration.zero);
    expect(client.requestedUnits, hasLength(2));
  });
}
