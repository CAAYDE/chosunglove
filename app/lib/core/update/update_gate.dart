import 'dart:async';

import 'package:in_app_update/in_app_update.dart';

enum UpdateStatus {
  /// 새 버전이 없거나 확인하지 못함.
  none,

  /// 새 버전을 받을 수 있음.
  available,

  /// 받는 중.
  downloading,

  /// 다 받았고 다시 시작하면 설치됨.
  downloaded,
}

enum DownloadResult {
  /// 다 받음.
  done,

  /// 사용자가 받지 않기로 함.
  declined,

  /// 동의했지만 네트워크나 저장 공간 문제로 받지 못함.
  failed,
}

class UpdateCheck {
  const UpdateCheck(this.status, {this.versionCode = 0});

  final UpdateStatus status;
  final int versionCode;
}

/// 스토어 업데이트 관문. 다음 앱에서도 재사용.
///
/// 모든 메서드는 예외를 던지지 않는다 (업데이트 안내가 안 돼도 게임은 계속된다).
abstract class UpdateGate {
  Future<UpdateCheck> check();

  /// 스토어의 업데이트 창을 띄우고, 동의하면 뒤에서 받는다.
  /// 받는 중에 취소되면 끝나지 않을 수 있으니 이 결과를 기다리며 다른 일을 막지 말 것.
  Future<DownloadResult> download();

  /// 앱을 다시 시작해 받아 둔 새 버전을 설치한다.
  void install();
}

/// 업데이트 안내를 쓰지 않는 환경(테스트, 웹 미리보기)용.
class NoUpdateGate implements UpdateGate {
  const NoUpdateGate();

  @override
  Future<UpdateCheck> check() async => const UpdateCheck(UpdateStatus.none);

  @override
  Future<DownloadResult> download() async => DownloadResult.failed;

  @override
  void install() {}
}

/// 구글 플레이 인앱 업데이트. 플레이 스토어를 거쳐 설치한 앱에서만 동작하고, 그 밖에는 늘 [UpdateStatus.none].
class PlayUpdateGate implements UpdateGate {
  const PlayUpdateGate();

  @override
  Future<UpdateCheck> check() async {
    try {
      final info = await InAppUpdate.checkForUpdate().timeout(const Duration(seconds: 15));
      final versionCode = info.availableVersionCode ?? 0;
      switch (info.installStatus) {
        case InstallStatus.downloaded:
          return UpdateCheck(UpdateStatus.downloaded, versionCode: versionCode);
        case InstallStatus.pending || InstallStatus.downloading || InstallStatus.installing:
          return UpdateCheck(UpdateStatus.downloading, versionCode: versionCode);
        case _:
          final available = info.updateAvailability == UpdateAvailability.updateAvailable && info.flexibleUpdateAllowed;
          return UpdateCheck(available ? UpdateStatus.available : UpdateStatus.none, versionCode: versionCode);
      }
    } catch (_) {
      return const UpdateCheck(UpdateStatus.none);
    }
  }

  @override
  Future<DownloadResult> download() async {
    try {
      return switch (await InAppUpdate.startFlexibleUpdate()) {
        AppUpdateResult.success => DownloadResult.done,
        AppUpdateResult.userDeniedUpdate => DownloadResult.declined,
        AppUpdateResult.inAppUpdateFailed => DownloadResult.failed,
      };
    } catch (_) {
      return DownloadResult.failed;
    }
  }

  @override
  void install() {
    // 플러그인이 이 호출에는 응답하지 않으므로 기다리지 않는다
    unawaited(InAppUpdate.completeFlexibleUpdate().catchError((_) {}));
  }
}
