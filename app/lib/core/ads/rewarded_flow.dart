import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'ad_gate.dart';

/// 보상형 광고를 보여주고, 사용자에게 필요한 표시(불러오는 중, 실패 안내)까지 처리한다.
///
/// - 광고가 바로 준비돼 있으면 아무 표시 없이 바로 뜬다.
/// - 불러오는 데 0.4초 넘게 걸리면 진행 표시를 띄우고, 광고가 뜨기 직전에 닫는다.
/// - 실패하거나 중간에 닫으면 짧은 안내를 보여준다. 보상은 [AdResult.earned]일 때만 줄 것.
Future<AdResult> showRewardedAd(BuildContext context, AdGate ads, String placement) async {
  // await 뒤에는 context를 쓰지 않도록 필요한 것을 미리 잡아 둔다
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);

  var spinnerOpen = false;
  void closeSpinner() {
    if (!spinnerOpen) return;
    spinnerOpen = false;
    if (navigator.mounted) navigator.pop();
  }

  final timer = Timer(const Duration(milliseconds: 400), () {
    if (!navigator.mounted) return;
    spinnerOpen = true;
    showDialog<void>(
      context: navigator.context,
      barrierDismissible: false,
      barrierColor: Colors.black26,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator(color: Palette.ink)),
      ),
    );
  });

  final AdResult result;
  try {
    result = await ads.showRewarded(
      placement,
      onAdReady: () {
        timer.cancel();
        closeSpinner();
      },
    );
  } finally {
    timer.cancel();
    closeSpinner();
  }

  switch (result) {
    case AdResult.earned:
      break;
    case AdResult.dismissed:
      messenger?.showSnackBar(const SnackBar(content: Text('광고를 끝까지 봐야 받을 수 있어요')));
    case AdResult.unavailable:
      messenger?.showSnackBar(const SnackBar(content: Text('광고를 불러오지 못했어요. 잠시 후 다시 시도해 주세요')));
  }
  return result;
}
