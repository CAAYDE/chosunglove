import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import 'ranking_screen.dart';

/// 지금 열고 있는 중인지. 랭킹 버튼을 연달아 눌러도 로그인 창이나 랭킹 화면이 겹쳐 뜨지 않게 한다.
Future<void>? _opening;

/// 랭킹을 여는 중인지 ("다시 시도"로 다시 여는 경우 포함). 이때는 다른 안내 창을 겹쳐 띄우지 않는다.
bool get isOpeningRanking => _opening != null;

/// "랭킹" 버튼을 눌렀을 때의 흐름: 로그인 확인 → 밀린 오늘 점수 올리기 → 오늘의 랭킹 화면.
/// 실패하면 이유를 짧게 안내한다. 랭킹이 안 돼도 게임에는 영향이 없다.
Future<void> openRanking(BuildContext context, AppServices services) => _run(context, services, retry: false);

Future<void> _run(BuildContext context, AppServices services, {required bool retry}) {
  if (!services.leaderboard.enabled) return Future.value();
  final running = _opening;
  if (running != null) return running;
  final future = _openRanking(context, services, retry: retry);
  _opening = future;
  future.whenComplete(() {
    if (identical(_opening, future)) _opening = null;
  }).ignore();
  return future;
}

Future<void> _openRanking(BuildContext context, AppServices services, {required bool retry}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  // 0.6초 넘게 걸리면 연결 중 표시 (그 전에 끝나면 안 띄운다. 기기에 따라 Play 게임즈 확인에 몇 초 걸린다)
  var loadingShown = false;
  final loadingTimer = Timer(const Duration(milliseconds: 600), () {
    loadingShown = true;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 30),
          content: Row(
            children: [
              SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
              SizedBox(width: 12),
              Text('Play 게임즈에 연결하는 중'),
            ],
          ),
        ),
      );
  });
  try {
    await _openRankingSteps(
      context,
      services,
      retry: retry,
      messenger: messenger,
      clearLoading: () {
        loadingTimer.cancel();
        if (loadingShown) {
          loadingShown = false;
          messenger?.hideCurrentSnackBar();
        }
      },
    );
  } finally {
    loadingTimer.cancel();
    if (loadingShown) messenger?.hideCurrentSnackBar();
  }
}

Future<void> _openRankingSteps(
  BuildContext context,
  AppServices services, {
  required bool retry,
  required ScaffoldMessengerState? messenger,
  required void Function() clearLoading,
}) async {
  final leaderboard = services.leaderboard;

  if (!await leaderboard.isSignedIn()) {
    // 이번 실행에서 이미 로그인이 실패했으면 (서버가 거부했거나 사용자가 취소) 창을 곧바로 다시 띄우지 않고,
    // 안내와 "다시 시도" 버튼을 보여준다. 누르면 그때 다시 시도한다 (콘솔 설정이 고쳐지면 앱을 다시 켜지 않아도 회복된다).
    if (leaderboard.lastSignInFailed && !retry) {
      clearLoading();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Play 게임즈에 로그인하지 못했어요'),
            action: SnackBarAction(
              label: '다시 시도',
              onPressed: () {
                if (context.mounted) _run(context, services, retry: true);
              },
            ),
          ),
        );
      return;
    }
    clearLoading(); // 로그인 창이 뜨므로 연결 중 표시는 내린다
    if (!await leaderboard.signIn()) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Play 게임즈에 로그인하지 못했어요. 잠시 후 다시 시도해 주세요')));
      return;
    }
  }
  // 오프라인 등으로 못 올린 오늘 점수가 있으면 먼저 올려서 랭킹에 바로 보이게 한다.
  // 결과 화면이 올리는 중이면 그 결과를 기다린다. 응답이 없어도 랭킹은 열리도록 시간 제한을 둔다.
  await services.dailySubmitter.flush().timeout(const Duration(seconds: 15), onTimeout: () => false);
  clearLoading();
  if (!context.mounted) return;
  // 기다리는 사이 다른 화면으로 갔으면 그 위에 열지 않는다
  if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
  // 화면이 닫힐 때까지 기다리지 않는다 (_opening을 바로 비워야 한다)
  unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RankingScreen())));
}
