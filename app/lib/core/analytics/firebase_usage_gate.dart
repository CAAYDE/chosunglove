import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';

import 'usage_log.dart';

/// 사용 기록 설정. `--dart-define-from-file=env/release.json`에 `"USAGE_LOG": "on"`이 있을 때만 켠다.
/// 앱을 구분하는 값은 빌드할 때 env/google-services.json에서 읽는다 (android/app/build.gradle.kts).
abstract final class UsageLogConfig {
  static const enabled = String.fromEnvironment('USAGE_LOG') == 'on';
}

/// Google Analytics for Firebase로 보낸다.
///
/// 매니페스트에서 수집을 꺼 두었기 때문에 [setCollecting]으로 켜기 전에는 아무것도 모으지 않는다.
/// 광고 ID, 광고용 신호, 자동 화면 기록도 매니페스트에서 껐다.
class FirebaseUsageGate implements UsageGate {
  Future<FirebaseAnalytics>? _analytics;

  @override
  bool get available => true;

  Future<FirebaseAnalytics> _ready() => _analytics ??= () async {
    await Firebase.initializeApp();
    return FirebaseAnalytics.instance;
  }();

  @override
  Future<void> setCollecting(bool on) async {
    final analytics = await _ready();
    await analytics.setAnalyticsCollectionEnabled(on);
    // 끄면 이 기기를 구분하던 앱 인스턴스 ID와 기기에 남은 기록도 지운다
    if (!on) await analytics.resetAnalyticsData();
  }

  @override
  Future<void> send(String name, Map<String, Object> params) async =>
      (await _ready()).logEvent(name: name, parameters: params);
}
