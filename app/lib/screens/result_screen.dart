import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../config.dart';
import '../core/ads/ad_gate.dart';
import '../core/ads/rewarded_flow.dart';
import '../core/leaderboard/leaderboard_service.dart';
import '../core/theme/app_theme.dart';
import '../game/daily_schedule.dart';
import '../game/game_controller.dart';
import '../game/records.dart';
import '../game/word_reporter.dart';
import '../widgets/chosung_tiles.dart';
import '../widgets/reminder_offer_dialog.dart';
import '../widgets/streak_card.dart';
import '../widgets/word_chip.dart';
import '../widgets/word_count_label.dart';
import 'game_screen.dart';
import 'ranking_flow.dart';
import 'share_sheet.dart';
import 'streak_celebration.dart';
import 'word_meaning_sheet.dart';

class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.mode,
    required this.chosung,
    required this.words,
    required this.score,
    required this.endReason,
    this.rejected = const [],
    this.puzzleNumber,
    this.gameDate,
    this.newPracticeBest = false,
    this.justFinished = true,
  });

  final GameMode mode;
  final String chosung;
  final List<String> words;

  /// 점수. 희귀 단어가 2점이라 단어 수와 다르다.
  final int score;
  final EndReason endReason;

  /// 이번 판에 사전에 없다고 나온 단어.
  final List<String> rejected;
  final int? puzzleNumber;
  final DateTime? gameDate;
  final bool newPracticeBest;

  /// 방금 끝난 게임이면 true. 홈에서 오늘 결과를 다시 볼 때는 false:
  /// 리뷰 요청을 띄우지 않고, 점수 제출과 로그인 창도 띄우지 않는다.
  final bool justFinished;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final services = AppScope.of(context);
  late final List<String> _missed = _computeMissed();
  late final int _rareCount = widget.words.where((w) => !services.dictionary.isCommon(widget.chosung, w)).length;
  bool _showAllMissed = false;
  bool _missedUnlocked = false;
  bool _started = false;
  Future<MyRank?>? _rank;

  /// 이날까지의 연속 기록과 최근 7일. 오늘의 초성이 아니면 0.
  int _streak = 0;
  List<StreakDay> _week = const [];

  /// 화면 전체 연출. 로그인 창과 알림 권유는 이것이 닫힌 뒤에 띄운다. 연출이 없는 날은 null.
  Future<void>? _celebration;

  bool get _isDaily => widget.mode == GameMode.daily;

  List<String> _computeMissed() {
    final missed = services.dictionary.missableFor(widget.chosung).difference(widget.words.toSet()).toList();
    missed.shuffle(Random(widget.chosung.hashCode)); // 같은 초성이면 같은 순서
    return missed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    final date = widget.gameDate;
    if (_isDaily && date != null) {
      _streak = services.records.currentStreak(date);
      _week = services.records.recentDays(date, 7);
      if (widget.justFinished && Records.isMilestone(_streak)) _celebration = _celebrate();
    }

    // 전에 연결이 안 돼서 못 보낸 단어 제보가 있으면 보낸다
    unawaited(services.wordReports.flush());

    // 더 보기 광고를 누를 가능성이 높으니 미리 불러둔다
    if (_missed.length > AppConfig.freeMissedWords) services.ads.preload(AdPlacements.missedWordsAll);
    if (_isDaily && services.leaderboard.enabled) _rank = _submitAndLoadRank();

    if (!widget.justFinished) return;
    // 오늘의 초성은 점수 제출(로그인 창이 뜰 수 있음)이 끝난 뒤에 묻는다. 그 밖에는 바로.
    if (_rank == null) _askSoon();
  }

  /// 점수가 올라가는 것을 보여준 뒤 연속 기록을 화면 전체로 축하한다.
  Future<void> _celebrate() async {
    await Future<void>.delayed(const Duration(milliseconds: 850));
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await showStreakCelebration(
      context,
      streak: _streak,
      days: _week,
      message: _streakMessage,
      fx: services.fx,
      onShare: _shareStreak,
    );
  }

  void _shareStreak(BuildContext context) => showStreakShareSheet(context, streak: _streak, days: _week);

  /// 한 번에 하나만 묻는다: 오늘의 초성 뒤에는 알림을 먼저 권하고(평생 한 번),
  /// 아니면 기분 좋은 순간(10개 이상 찾았거나 연습 최고 기록 갱신)에 리뷰를 부탁한다.
  /// 다른 창(Play 게임즈 로그인 창 등)이 떠 있으면 건너뛴다: 구글 창 두 개가 겹치고, 몇 번 안 되는 요청 기회를 날린다.
  Future<void> _askSoon({bool signInShown = false}) async {
    await _celebration;
    final happy = widget.words.length >= 10 || widget.newPracticeBest;
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
      // 네이티브 창(Play 게임즈 등)은 Flutter 화면이 아니라서, 앱이 앞에 있는지로 확인한다
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      if (_isDaily && services.reminders.shouldOffer(signInShown: signInShown)) {
        showReminderOffer(context, services.reminders);
        return;
      }
      // 이번에 로그인 창을 띄웠다면 리뷰 요청은 다음 기회로 (창이 연달아 뜨지 않게)
      if (!happy || signInShown) return;
      services.review.maybeAsk(gamesPlayed: services.records.gamesPlayed, happyMoment: true);
    });
  }

  /// 오늘의 초성이면 점수를 랭킹에 올리고 내 순위를 가져온다.
  Future<MyRank?> _submitAndLoadRank() async {
    final date = widget.gameDate;
    final score = widget.score;
    if (widget.justFinished && date != null) {
      if (_celebration != null) {
        // 점수는 바로 올리고, 로그인이 필요하면 창은 축하가 끝난 뒤에 띄운다
        await services.dailySubmitter.submit(date, score: score);
        await _celebration;
      }
      await services.dailySubmitter.submit(date, score: score, signInIfNeeded: true);
      if (mounted) _askSoon(signInShown: services.dailySubmitter.lastSubmitShowedSignIn);
    }
    if (!mounted || !await services.leaderboard.isSignedIn()) return null;
    // 올린 직후에는 순위에 바로 반영되지 않을 수 있어서, 내 점수가 보일 때까지 몇 번 다시 확인한다
    for (var i = 0; i < 3; i++) {
      final rank = await services.leaderboard.loadMyDailyRank();
      if (rank != null && rank.score == score) return rank;
      if (!mounted || i == 2) return null;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return null;
  }

  /// 처음 펼칠 때만 광고. 한 번 열면 이 화면에서는 자유롭게 접고 펼 수 있다.
  Future<void> _toggleAllMissed() async {
    if (_showAllMissed) {
      setState(() => _showAllMissed = false);
      return;
    }
    if (!_missedUnlocked) {
      final result = await showRewardedAd(context, services.ads, AdPlacements.missedWordsAll);
      if (result != AdResult.earned || !mounted) return;
    }
    setState(() {
      _missedUnlocked = true;
      _showAllMissed = true;
    });
  }

  void _showMeaning(String word) {
    services.fx.tap();
    showWordMeaning(context, services.meanings, chosung: widget.chosung, word: word);
  }

  /// 있는 단어인데 없다고 나왔을 때. 한 번 누르면 바로 보낸다.
  void _report(String word) {
    services.fx.tap();
    services.wordReports.report(word);
  }

  void _share() => showShareSheet(
    context,
    daily: _isDaily,
    chosung: widget.chosung,
    score: widget.score,
    rareFlags: [for (final w in widget.words) !services.dictionary.isCommon(widget.chosung, w)],
    rank: _rank,
  );

  /// 연속 기록 카드의 문구. 이날 보호권을 쓰거나 받았으면 그것부터 알린다.
  String get _streakMessage {
    final event = services.records.streakEventFor(widget.gameDate!);
    if (event == null) {
      if (Records.isMilestone(_streak)) return '$_streak일을 채웠어요. 정말 대단해요';
      return '내일도 오면 ${_streak + 1}일이에요';
    }
    return [
      if (event.shieldsUsed > 0) '보호권 ${event.shieldsUsed}개를 써서 ${event.streak}일 연속으로 이어졌어요',
      if (event.shieldEarned) '${event.streak}일 연속 참여로 보호권 1개를 받았어요',
    ].join('\n');
  }

  void _playAgain() {
    final next = services.nextPracticeChosung();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => GameScreen(mode: GameMode.practice, chosung: next),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final score = widget.score;
    // 섞어 둔 목록의 앞쪽부터 보여주므로 펼쳐도 처음 5개는 그대로 유지된다
    final visibleMissed = _missed
        .take(_showAllMissed ? AppConfig.unlockedMissedWords : AppConfig.freeMissedWords)
        .toList();
    final hasMoreMissed = _missed.length > AppConfig.freeMissedWords;

    return Scaffold(
      appBar: AppBar(title: Text(_isDaily ? DailySchedule.title(widget.puzzleNumber) : '연습 결과')),
      // 주요 버튼은 엄지가 닿는 화면 아래쪽에 고정
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: _isDaily
              ? Row(
                  children: [
                    Expanded(
                      child: services.leaderboard.enabled
                          ? OutlinedButton(onPressed: () => openRanking(context, services), child: const Text('랭킹'))
                          : OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('홈으로')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _share,
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('결과 공유하기'),
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _share,
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('공유'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(onPressed: _playAgain, child: const Text('다시 하기')),
                    ),
                  ],
                ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Center(child: ChosungTiles(chosung: widget.chosung, size: 64)),
          const SizedBox(height: 20),
          Center(
            child: TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: score),
              duration: Duration(milliseconds: 400 + score * 30),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) =>
                  Text('$v점', style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900, height: 1.1)),
            ),
          ),
          if (_rank != null)
            FutureBuilder<MyRank?>(
              future: _rank,
              builder: (context, snapshot) {
                final rank = snapshot.data;
                if (rank == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Center(
                    child: Text(
                      '현재 ${rank.rank}위',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.5),
                    ),
                  ),
                );
              },
            ),
          if (widget.words.isNotEmpty) ...[
            const SizedBox(height: 4),
            Center(
              child: Text(
                wordCountLabel(total: widget.words.length, rare: _rareCount),
                style: const TextStyle(color: Palette.inkSoft, fontSize: 16, fontWeight: FontWeight.w600, height: 1.5),
              ),
            ),
          ],
          if (_streak > 0) ...[
            const SizedBox(height: 20),
            StreakCard(
              streak: _streak,
              days: _week,
              message: _streakMessage,
              fx: services.fx,
              // 화면 전체 연출이 있는 날은 카드까지 따로 움직이지 않는다
              animate: widget.justFinished && _celebration == null,
              onShare: Records.isMilestone(_streak) ? () => _shareStreak(context) : null,
            ),
          ],
          const SizedBox(height: 32),
          const _SectionTitle('내가 찾은 단어'),
          if (widget.words.isNotEmpty) const _Hint(_meaningHint),
          const SizedBox(height: 10),
          if (widget.words.isEmpty)
            const Text('이번엔 하나도 못 찾았어요', style: TextStyle(color: Palette.inkSoft))
          else
            WordChipGrid(
              chips: [
                for (final w in widget.words)
                  WordChip(
                    word: w,
                    style: services.dictionary.isCommon(widget.chosung, w) ? WordChipStyle.found : WordChipStyle.rare,
                    fill: true,
                    onTap: () => _showMeaning(w),
                  ),
              ],
            ),
          if (widget.rejected.isNotEmpty) ...[
            const SizedBox(height: 32),
            const _SectionTitle('사전에 없던 단어'),
            if (services.wordReports.enabled) ...[
              const _Hint('있는 단어라면 제보해 주세요'),
              const SizedBox(height: 6),
              for (final w in widget.rejected)
                _RejectedRow(
                  word: w,
                  reporter: services.wordReports,
                  onTap: () => _showMeaning(w),
                  onReport: () => _report(w),
                ),
            ] else ...[
              const SizedBox(height: 10),
              WordChipGrid(
                chips: [
                  for (final w in widget.rejected)
                    WordChip(word: w, style: WordChipStyle.missed, fill: true, onTap: () => _showMeaning(w)),
                ],
              ),
            ],
          ],
          if (_missed.isNotEmpty) ...[
            const SizedBox(height: 32),
            const _SectionTitle('놓친 단어'),
            if (widget.words.isEmpty) const _Hint(_meaningHint),
            const SizedBox(height: 10),
            WordChipGrid(
              chips: [
                for (final w in visibleMissed)
                  WordChip(word: w, style: WordChipStyle.missed, fill: true, onTap: () => _showMeaning(w)),
              ],
            ),
            if (hasMoreMissed) ...[
              const SizedBox(height: 12),
              Center(
                child: TextButton.icon(
                  onPressed: _toggleAllMissed,
                  icon: Icon(
                    _showAllMissed
                        ? Icons.expand_less_rounded
                        : _missedUnlocked
                        ? Icons.expand_more_rounded
                        : Icons.play_circle_outline_rounded,
                  ),
                  label: Text(
                    _showAllMissed
                        ? '접기'
                        : _missedUnlocked
                        ? '더 보기'
                        : '광고 보고 더 보기',
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// 사전에 없던 단어 한 줄: 왼쪽은 단어(누르면 사전 안내), 오른쪽은 제보 버튼.
class _RejectedRow extends StatelessWidget {
  const _RejectedRow({required this.word, required this.reporter, required this.onTap, required this.onReport});

  final String word;
  final WordReporter reporter;
  final VoidCallback onTap;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        WordChip(word: word, style: WordChipStyle.missed, onTap: onTap),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: ListenableBuilder(
              listenable: reporter,
              builder: (context, _) {
                final done = reporter.isReported(word);
                return TextButton.icon(
                  onPressed: done ? null : onReport,
                  style: TextButton.styleFrom(
                    disabledForegroundColor: Palette.good,
                    textStyle: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  icon: done ? const Icon(Icons.check_rounded, size: 18) : null,
                  label: Text(done ? '제보했어요' : '제보하기', semanticsLabel: done ? '$word 제보했어요' : '$word 제보하기'),
                );
              },
            ),
          ),
        ),
      ],
    ),
  );
}

const _meaningHint = '단어를 누르면 뜻을 볼 수 있어요';

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Text(text, style: const TextStyle(fontSize: 13, height: 1.5, color: Palette.inkSoft)),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800));
  }
}
