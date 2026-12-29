import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../config.dart';
import '../core/ads/ad_gate.dart';
import '../core/ads/rewarded_flow.dart';
import '../core/theme/app_theme.dart';
import '../game/daily_schedule.dart';
import '../game/game_controller.dart';
import '../game/records.dart';
import '../widgets/chosung_tiles.dart';
import '../widgets/how_to_play_dialog.dart';
import '../widgets/streak_widgets.dart';
import '../widgets/update_ready_dialog.dart';
import 'game_screen.dart';
import 'ranking_flow.dart';
import 'result_screen.dart';
import 'settings_screen.dart';
import 'streak_history_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final services = AppScope.of(context);
  Timer? _clock;
  DateTime _gameDate = DailySchedule.gameDate();

  /// 광고를 보는 중. 이때는 업데이트 안내를 겹쳐 띄우지 않는다.
  bool _watchingAd = false;

  /// 홈이 맨 위에 보이는지 (게임이나 창에서 돌아온 순간을 알아내려고 기억한다).
  bool _onTop = false;

  /// 스토어의 업데이트 창이 뜨기를 기다리는 동안 입력을 막는다.
  Timer? _sheetWait;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // 설치 후 첫 실행이면 게임 방법 안내
      await _maybeShowHowTo();
      if (mounted) _checkUpdate();
    });
  }

  Future<void> _maybeShowHowTo() async {
    if (!mounted || services.settings.howToSeen) return;
    await services.settings.markHowToSeen();
    if (mounted) await showHowToPlayDialog(context);
  }

  /// 새 버전 안내. 홈이 맨 위에 보일 때만 띄워 게임이나 다른 창을 방해하지 않는다.
  void _checkUpdate() {
    bool canShow() {
      if (!mounted || _watchingAd || isOpeningRanking) return false;
      final state = WidgetsBinding.instance.lifecycleState;
      return (state == null || state == AppLifecycleState.resumed) && (ModalRoute.of(context)?.isCurrent ?? false);
    }

    unawaited(
      services.updates.run(
        canShow: canShow,
        onStoreSheet: _waitForStoreSheet,
        askRestart: () => showUpdateReadyDialog(context),
      ),
    );
  }

  /// 창이 뜨기 직전에 "오늘의 초성 도전하기"를 누르면 하루 한 번뿐인 게임 위로 창이 덮인다. 그 틈의 입력을 막는다.
  /// 앱이 뒤로 가는 신호는 창이 보이기 전에 오므로 그때 풀지 않는다. 창이 닫히거나 3초가 지나면 푼다.
  void _waitForStoreSheet() {
    _sheetWait?.cancel();
    setState(() => _sheetWait = Timer(const Duration(seconds: 3), _endStoreSheetWait));
  }

  void _endStoreSheetWait() {
    if (_sheetWait == null) return;
    _sheetWait!.cancel();
    setState(() => _sheetWait = null);
  }

  /// 안드로이드 뒤로가기: 바로 종료하지 않고 한 번 묻는다.
  Future<void> _confirmExit() async {
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('게임을 종료할까요?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('종료')),
        ],
      ),
    );
    if (exit == true) await SystemNavigator.pop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _endStoreSheetWait();
    _refresh();
    _checkUpdate();
  }

  /// 오후 4시가 지나면 새 초성으로 자동 전환.
  void _refresh() {
    if (!mounted) return;
    final date = DailySchedule.gameDate();
    if (date != _gameDate) unawaited(services.reminders.refresh());
    setState(() => _gameDate = date);
    // 게임은 결과 화면으로 바뀌며 끝나서 _go의 push가 먼저 끝난다. 홈이 실제로 다시 보이는 순간에 확인한다
    final onTop = ModalRoute.of(context)?.isCurrent ?? false;
    if (onTop && !_onTop) _checkUpdate();
    _onTop = onTop;
  }

  @override
  void dispose() {
    _clock?.cancel();
    _sheetWait?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _go(Widget screen) async {
    if (_sheetWait != null) return; // 입력을 막기 전에 이미 누르고 있던 버튼
    services.fx.tap();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _refresh();
  }

  void _playDaily(String chosung, int number) =>
      _go(GameScreen(mode: GameMode.daily, chosung: chosung, gameDate: _gameDate, puzzleNumber: number));

  /// 이미 한 오늘의 초성 결과를 다시 본다.
  void _openTodayResult(String chosung, int number, DailyRecord record) => _go(
    ResultScreen(
      mode: GameMode.daily,
      chosung: chosung,
      words: record.words,
      score: record.score,
      rejected: record.rejected,
      endReason: EndReason.timeUp,
      puzzleNumber: number,
      gameDate: _gameDate,
      justFinished: false,
    ),
  );

  /// 개발용 빌드에서만: 카드를 길게 누르면 오늘 기록을 지워 다시 도전할 수 있게 한다.
  Future<void> _debugResetToday() async {
    await services.records.debugClearDaily(_gameDate);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('개발용: 오늘 기록을 지웠어요')));
    _refresh();
  }

  /// 광고를 끝까지 보면 보호권 1개. 광고를 보는 사이 오후 4시가 지나도 누른 날 기준으로 준다.
  Future<void> _chargeShield() async {
    services.fx.tap();
    final date = _gameDate;
    final messenger = ScaffoldMessenger.of(context);
    _watchingAd = true;
    final AdResult result;
    try {
      result = await showRewardedAd(context, services.ads, AdPlacements.streakShield);
    } finally {
      _watchingAd = false;
      if (mounted) _checkUpdate(); // 광고를 보는 사이 새 버전을 다 받았으면 여기서 묻는다
    }
    if (result != AdResult.earned || !await services.records.chargeShield(date)) return;
    unawaited(services.reminders.refresh());
    messenger.showSnackBar(const SnackBar(content: Text('보호권 1개를 받았어요')));
    _refresh();
  }

  void _openStreak() {
    services.fx.tap();
    showStreakHistory(context, records: services.records, gameDate: _gameDate, fx: services.fx);
  }

  void _playPractice() {
    _go(GameScreen(mode: GameMode.practice, chosung: services.nextPracticeChosung()));
  }

  @override
  Widget build(BuildContext context) {
    final schedule = services.schedule;
    final records = services.records;
    final chosung = schedule.chosungFor(_gameDate);
    final number = schedule.puzzleNumber(_gameDate);
    final record = records.dailyFor(_gameDate);
    final streak = records.currentStreak(_gameDate);

    final played = record != null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: AbsorbPointer(
        absorbing: _sheetWait != null,
        child: Scaffold(
          appBar: AppBar(
            title: const Text(AppConfig.appName, style: TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              IconButton(icon: const Icon(Icons.settings_outlined), onPressed: () => _go(const SettingsScreen())),
            ],
          ),
          // 내용이 화면에 다 들어가면 스크롤되지 않고, 당겨도 늘어나는 효과가 없게
          body: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
            child: ListView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                GestureDetector(
                  onTap: record == null ? null : () => _openTodayResult(chosung, number, record),
                  onLongPress: kDebugMode ? _debugResetToday : null,
                  child: _TodayCard(
                    chosung: chosung,
                    number: number,
                    score: record?.score,
                    untilNext: DailySchedule.untilNext(),
                  ),
                ),
                const SizedBox(height: 12),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _StatTile(
                          label: '연속 참여',
                          value: '$streak일',
                          onTap: _openStreak,
                          footer: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final day in records.recentDays(_gameDate, 7))
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                                  child: GrassCell(day: day, size: 9),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatTile(label: '최장 연속', value: '${records.bestStreak}일'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatTile(label: '연습 최고', value: '${records.practiceBest}점'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _ShieldRow(
                  left: records.shieldsLeft(_gameDate),
                  inUse: records.shieldsInUse(_gameDate),
                  streak: streak,
                  onCharge: records.canChargeShield(_gameDate) ? _chargeShield : null,
                ),
              ],
            ),
          ),
          // 주요 버튼은 엄지가 닿는 화면 아래쪽에 고정
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              // 배치는 항상 같게 두고, 오늘의 초성을 이미 했으면 큰 버튼만 "도전 완료"로 비활성화
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _playPractice,
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('연습 모드'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // 랭킹은 Play 게임즈 리더보드 ID가 설정된 빌드에서만 켜진다
                      Expanded(
                        child: services.leaderboard.enabled
                            ? OutlinedButton(onPressed: () => openRanking(context, services), child: const Text('랭킹'))
                            : const OutlinedButton(onPressed: null, child: Text('랭킹 (준비 중)')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (played)
                    FilledButton.icon(
                      onPressed: null,
                      style: FilledButton.styleFrom(
                        disabledBackgroundColor: Palette.line,
                        disabledForegroundColor: Palette.inkSoft,
                      ),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('오늘의 초성 도전 완료'),
                    )
                  else
                    FilledButton(onPressed: () => _playDaily(chosung, number), child: const Text('오늘의 초성 도전하기')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.chosung, required this.number, required this.score, required this.untilNext});

  final String chosung;
  final int number;
  final int? score;
  final Duration untilNext;

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final played = score != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(color: Palette.card, borderRadius: BorderRadius.circular(24)),
      child: Column(
        children: [
          Text(
            DailySchedule.title(number),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Palette.inkSoft),
          ),
          const SizedBox(height: 16),
          // 미리 단어를 준비하지 못하게, 도전하기 전에는 초성을 가린다
          ChosungTiles(chosung: played ? chosung : ChosungTiles.hidden, size: 96, dark: !played),
          const SizedBox(height: 20),
          if (!played)
            const Text(
              '3초를 센 뒤 초성이 공개되고\n바로 60초가 시작돼요',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, height: 1.5, color: Palette.inkSoft),
            )
          else
            Text('오늘 기록 $score점', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
          if (played) ...[
            const SizedBox(height: 4),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '결과 보기',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Palette.inkSoft),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: Palette.inkSoft),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            '다음 초성까지 ${_fmt(untilNext)}',
            style: const TextStyle(color: Palette.inkSoft, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()]),
          ),
          const Text('매일 오후 4시에 새 초성이 열려요', style: TextStyle(color: Palette.inkSoft, fontSize: 12)),
        ],
      ),
    );
  }
}

/// 연속 보호권 안내. 지금 보호권으로 버티는 중이면 그 사실을 먼저 알린다.
class _ShieldRow extends StatelessWidget {
  const _ShieldRow({required this.left, required this.inUse, required this.streak, required this.onCharge});

  final int left;
  final int inUse;
  final int streak;

  /// 광고로 채울 수 있을 때만. 보호권으로 버티는 중에는 도전이 먼저라서 버튼을 숨긴다.
  final VoidCallback? onCharge;

  @override
  Widget build(BuildContext context) {
    final protecting = inUse > 0;
    final title = protecting ? '보호권이 $streak일 연속을 지켰어요' : '연속 보호권 $left개';
    final body = protecting
        ? '오늘 도전하면 ${streak + 1}일로 이어져요. 남은 보호권 $left개'
        : switch (left) {
            0 => '${Records.shieldEveryDays}일 연속 참여하면 1개를 받아요',
            1 => '하루 쉬어도 연속 기록이 이어져요',
            _ => '$left일 쉬어도 연속 기록이 이어져요',
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: Palette.card, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Icon(
            left > 0 || protecting ? Icons.shield_rounded : Icons.shield_outlined,
            color: protecting ? Palette.accent : Palette.inkSoft,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
              ],
            ),
          ),
          if (onCharge != null && !protecting)
            TextButton.icon(
              onPressed: onCharge,
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('광고 보고 +1'),
            ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, this.footer, this.onTap});

  final String label;
  final String value;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      child: Material(
        color: Palette.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(fontSize: 12, color: Palette.inkSoft)),
                if (footer != null) ...[const SizedBox(height: 7), footer!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
