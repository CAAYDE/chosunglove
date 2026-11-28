import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'rewarded_ad_gate.dart';

/// AdMob 시작 절차: 이용자 동의(UMP) 확인 → 광고 요청 설정 → SDK 초기화.
///
/// - 동의가 필요한 지역(EEA, 영국 등)에서는 동의 창이 뜬다. 한국에서는 보통 아무것도 안 뜬다.
///   (AdMob 콘솔의 "개인정보 보호 및 메시지"에 동의 메시지를 만들어 둬야 실제로 뜬다)
/// - 동의를 못 받으면 광고를 요청하지 않는다 ([canRequestAds]가 false).
/// - 광고 최대 콘텐츠 등급은 T (13세 이상 대상 서비스, 맞춤 광고는 그대로 사용).
class AdMobStartup {
  Future<bool>? _started;

  /// 광고를 요청해도 되는지. 처음 부르면 시작 절차를 실행하고, 이후에는 같은 결과를 돌려준다.
  Future<bool> canRequestAds() => _started ??= _start();

  Future<bool> _start() async {
    try {
      await _updateConsent().timeout(const Duration(seconds: 20), onTimeout: () {});
      // 동의 확인이 실패해도, 이전에 받은 동의가 있으면 광고를 요청할 수 있다 (SDK가 판단)
      if (!await ConsentInformation.instance.canRequestAds()) return false;

      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(maxAdContentRating: MaxAdContentRating.t, testDeviceIds: AdConfig.testDeviceIds),
      );
      await MobileAds.instance.initialize();
      return true;
    } catch (e) {
      _log('AdMob 시작 실패: $e');
      return false;
    }
  }

  Future<void> _updateConsent() {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        try {
          await ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
            if (error != null && kDebugMode) debugPrint('동의 양식 오류: ${error.message}');
            if (!done.isCompleted) done.complete();
          });
        } catch (_) {
          if (!done.isCompleted) done.complete();
        }
      },
      (FormError error) {
        if (kDebugMode) debugPrint('동의 정보 갱신 실패: ${error.message}');
        if (!done.isCompleted) done.complete();
      },
    );
    return done.future;
  }

  /// 광고 개인정보 설정을 다시 열어야 하는 지역인지.
  Future<bool> privacyOptionsRequired() async {
    try {
      await canRequestAds();
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  Future<void> showPrivacyOptions() async {
    final done = Completer<void>();
    try {
      await ConsentForm.showPrivacyOptionsForm((FormError? error) {
        if (!done.isCompleted) done.complete();
      });
    } catch (_) {
      if (!done.isCompleted) done.complete();
      return;
    }
    await done.future.timeout(const Duration(minutes: 5), onTimeout: () {});
  }
}

void _log(String message) {
  // 디버그 빌드에서만 출력 (릴리스에서는 아무것도 남기지 않는다)
  if (kDebugMode) debugPrint('[광고] $message');
}

/// [RewardedAdClient]의 AdMob 구현.
class AdMobRewardedClient implements RewardedAdClient {
  AdMobRewardedClient(this._startup);

  final AdMobStartup _startup;

  @override
  Future<LoadedRewardedAd?> load(String adUnitId) async {
    final watch = Stopwatch()..start();
    if (!await _startup.canRequestAds()) {
      _log('광고 요청 불가 (동의 또는 초기화 실패) ${watch.elapsedMilliseconds}ms');
      return null;
    }
    _log('광고 요청 시작 (준비 ${watch.elapsedMilliseconds}ms)');

    final done = Completer<LoadedRewardedAd?>();
    var timedOut = false;
    unawaited(
      RewardedAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _log('광고 불러옴 ${watch.elapsedMilliseconds}ms${timedOut ? ' (시간 초과 뒤 도착, 버림)' : ''}');
            if (timedOut || done.isCompleted) {
              ad.dispose(); // 늦게 도착한 광고는 버린다 (누수 방지)
              return;
            }
            done.complete(_AdMobLoadedAd(ad));
          },
          onAdFailedToLoad: (error) {
            _log('광고 불러오기 실패 code=${error.code} ${error.message} ${watch.elapsedMilliseconds}ms');
            if (!done.isCompleted) done.complete(null);
          },
        ),
      ),
    );
    return done.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        timedOut = true;
        _log('광고 불러오기 20초 초과');
        return null;
      },
    );
  }
}

class _AdMobLoadedAd implements LoadedRewardedAd {
  _AdMobLoadedAd(this._ad);

  final RewardedAd _ad;

  @override
  Future<ShowOutcome> show() {
    final done = Completer<ShowOutcome>();
    var earned = false;
    _ad.fullScreenContentCallback = FullScreenContentCallback(
      // 보상은 광고가 닫힌 뒤에 확정한다 (끝까지 봤는지는 onUserEarnedReward로 알 수 있다)
      onAdDismissedFullScreenContent: (_) {
        if (!done.isCompleted) done.complete(earned ? ShowOutcome.earned : ShowOutcome.dismissed);
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        _log('광고 표시 실패 code=${error.code} ${error.message}');
        if (!done.isCompleted) done.complete(ShowOutcome.failed);
      },
    );
    unawaited(_ad.setImmersiveMode(true));
    _ad.show(onUserEarnedReward: (_, _) => earned = true).catchError((Object _) {
      if (!done.isCompleted) done.complete(ShowOutcome.failed);
    });
    return done.future;
  }

  @override
  void dispose() => _ad.dispose();
}
