import 'dart:async';

import 'ad_gate.dart';

/// 광고를 보여준 결과 (SDK 쪽).
enum ShowOutcome { earned, dismissed, failed }

/// 불러온 광고 하나. 한 번 보여주면 다시 쓸 수 없다.
abstract class LoadedRewardedAd {
  /// 광고를 띄우고, 닫힐 때까지 기다려서 결과를 돌려준다.
  Future<ShowOutcome> show();

  void dispose();
}

/// 광고 SDK와의 경계. 실제 구현은 AdMob, 테스트에서는 가짜.
abstract class RewardedAdClient {
  /// 광고를 불러온다. 실패하면 null (예외를 던지지 않는다).
  Future<LoadedRewardedAd?> load(String adUnitId);
}

class _Slot {
  LoadedRewardedAd? ad;
  DateTime? loadedAt;
  Future<LoadedRewardedAd?>? loading;

  /// 마지막으로 불러오기에 실패한 시각. 미리 불러오기는 잠시 쉬고, 사용자가 누를 때는 바로 다시 시도한다.
  DateTime? failedAt;
}

/// 보상형 광고를 미리 불러두고, 보여주고, 다음 광고를 준비하는 로직.
///
/// 규칙
/// - 위치(placement)마다 광고 1개를 미리 불러둔다.
/// - 불러온 지 [maxAge]가 지나면 만료로 보고 버린다.
/// - 준비된 광고가 없으면 [loadTimeout]까지만 기다린다. 못 불러오면 [AdResult.unavailable] (보상 없음).
/// - 동시에 두 광고를 띄우지 않는다.
/// - 불러오기에 실패하면 [preloadCooldown] 동안 미리 불러오기를 하지 않는다 (오프라인, 광고 재고 없음일 때 요청 폭주 방지).
///   사용자가 직접 광고를 누르면 쉬는 중이어도 다시 시도한다.
class RewardedAdGate implements AdGate {
  RewardedAdGate({
    required this.client,
    required this.unitIds,
    this.loadTimeout = const Duration(seconds: 5),
    this.maxAge = const Duration(minutes: 50),
    this.preloadCooldown = const Duration(seconds: 30),
    DateTime Function()? now,
    Future<bool> Function()? warmUpTask,
    Future<bool> Function()? privacyOptionsRequiredCheck,
    Future<void> Function()? showPrivacyOptionsForm,
  }) : _now = now ?? DateTime.now,
       _warmUpAction = warmUpTask,
       _privacyRequired = privacyOptionsRequiredCheck,
       _showPrivacy = showPrivacyOptionsForm;

  final RewardedAdClient client;

  /// 위치 이름 → 광고 단위 ID
  final Map<String, String> unitIds;
  final Duration loadTimeout;
  final Duration maxAge;
  final Duration preloadCooldown;
  final DateTime Function() _now;
  final Future<bool> Function()? _warmUpAction;
  final Future<bool> Function()? _privacyRequired;
  final Future<void> Function()? _showPrivacy;

  final Map<String, _Slot> _slots = {};
  bool _showing = false;

  _Slot _slot(String placement) => _slots.putIfAbsent(placement, _Slot.new);

  /// 준비된 광고를 꺼낸다. 만료됐으면 버리고 null.
  LoadedRewardedAd? _takeReady(_Slot slot) {
    final ad = slot.ad;
    if (ad == null) return null;
    slot.ad = null;
    final at = slot.loadedAt;
    if (at == null || _now().difference(at) >= maxAge) {
      ad.dispose();
      return null;
    }
    return ad;
  }

  /// 같은 위치를 동시에 두 번 불러오지 않는다. 끝나면 로딩 표시를 지운다.
  Future<LoadedRewardedAd?> _load(String placement) {
    final slot = _slot(placement);
    final existing = slot.loading;
    if (existing != null) return existing;
    final future = _doLoad(slot, placement);
    slot.loading = future;
    // _doLoad가 바로 끝나더라도 위 대입 뒤에 지워지도록 whenComplete로 정리한다
    unawaited(
      future.whenComplete(() {
        if (identical(slot.loading, future)) slot.loading = null;
      }),
    );
    return future;
  }

  Future<LoadedRewardedAd?> _doLoad(_Slot slot, String placement) async {
    try {
      final unit = unitIds[placement];
      if (unit == null || unit.isEmpty) return null;
      final ad = await client.load(unit);
      if (ad == null) {
        slot.failedAt = _now();
        return null;
      }
      slot.failedAt = null;
      // 이미 다른 광고가 준비돼 있으면 새로 받은 건 버린다 (누수 방지)
      if (slot.ad != null) {
        ad.dispose();
        return slot.ad;
      }
      slot.ad = ad;
      slot.loadedAt = _now();
      return ad;
    } catch (_) {
      slot.failedAt = _now();
      return null;
    }
  }

  @override
  void warmUp() {
    final task = _warmUpAction;
    if (task != null) unawaited(task().catchError((Object _) => false));
  }

  @override
  void preload(String placement) {
    final slot = _slot(placement);
    if (slot.ad != null || slot.loading != null) return;
    final failedAt = slot.failedAt;
    if (failedAt != null && _now().difference(failedAt) < preloadCooldown) return;
    unawaited(_load(placement));
  }

  @override
  Future<AdResult> showRewarded(String placement, {void Function()? onAdReady}) async {
    if (_showing) return AdResult.unavailable;
    _showing = true;
    try {
      final slot = _slot(placement);
      var ad = _takeReady(slot);
      if (ad == null) {
        // 불러오는 중이거나 아직 없음: 제한 시간까지만 기다린다.
        // 시간이 지나도 불러오기는 계속되고, 끝나면 slot에 남아 다음에 쓰인다.
        final loaded = await _load(placement).timeout(loadTimeout, onTimeout: () => null);
        if (loaded == null) return AdResult.unavailable;
        ad = _takeReady(slot);
        if (ad == null) return AdResult.unavailable;
      }

      onAdReady?.call();
      final ShowOutcome outcome;
      try {
        outcome = await ad.show();
      } catch (_) {
        return AdResult.unavailable;
      } finally {
        ad.dispose();
        preload(placement); // 다음 광고 준비
      }
      switch (outcome) {
        case ShowOutcome.earned:
          return AdResult.earned;
        case ShowOutcome.dismissed:
          return AdResult.dismissed;
        case ShowOutcome.failed:
          return AdResult.unavailable;
      }
    } finally {
      _showing = false;
    }
  }

  @override
  Future<bool> privacyOptionsRequired() async => (await _privacyRequired?.call()) ?? false;

  @override
  Future<void> showPrivacyOptions() async => _showPrivacy?.call();
}
