import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../config.dart';
import '../core/ads/ad_gate.dart';
import '../core/ads/rewarded_flow.dart';
import '../core/theme/app_theme.dart';
import '../game/daily_schedule.dart';
import '../game/game_controller.dart';
import '../game/records.dart';
import '../widgets/chosung_tiles.dart';
import '../widgets/shake.dart';
import '../widgets/word_chip.dart';
import 'result_screen.dart';

enum GameMode { daily, practice }

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.mode, required this.chosung, this.gameDate, this.puzzleNumber});

  final GameMode mode;
  final String chosung;

  /// 오늘의 초성일 때만.
  final DateTime? gameDate;
  final int? puzzleNumber;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final services = AppScope.of(context);
  GameController? _game;
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _shake = ShakeController();

  int _countdown = 3;
  Timer? _countdownTimer;
  String _message = '';
  Color _messageColor = Palette.inkSoft;
  Timer? _messageTimer;
  bool _revived = false;

  /// 부활 광고를 이번 판에 미리 불러오라고 이미 요청했는지 (매 틱마다 다시 요청하지 않게)
  bool _revivePreloadRequested = false;
  bool _finishing = false;
  int? _lastTickSecond;

  /// 마지막 몇 초 동안 매초 진동으로 긴장감
  static const _tickFromSecond = 5;

  bool get _isDaily => widget.mode == GameMode.daily;

  /// 화면에 보여 줄 초성. 오늘의 초성은 시간이 흐르기 시작할 때 공개한다.
  /// 카운트다운에서는 기록 없이 나갈 수 있어서, 그때 보이면 미리 보고 준비한 뒤 다시 들어올 수 있다.
  String get _shownChosung => _isDaily && _game!.phase == GamePhase.ready ? ChosungTiles.hidden : widget.chosung;

  String get _revivePlacement => _isDaily ? AdPlacements.dailyRevive : AdPlacements.practiceRevive;

  /// 부활 규칙: 한 판에 한 번, 목숨 1개.
  /// 연습은 시간을 더 주고, 오늘의 초성은 시간을 더하지 않는 대신 남은 시간이 충분할 때만 권한다.
  bool get _reviveWorthOffering => !_revived && (!_isDaily || _game!.remaining >= AppConfig.dailyReviveMinRemaining);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_game != null) return;
    final game = GameController(
      chosung: widget.chosung,
      dictionary: services.dictionary,
      duration: AppConfig.gameDuration,
      maxLives: AppConfig.maxLives,
      onRecordChanged: _isDaily
          ? (found, rejected) => services.records.saveDaily(
              widget.gameDate!,
              DailyRecord(chosung: widget.chosung, words: found, rejected: rejected, score: _game!.score),
            )
          : null,
    );
    game.addListener(_onGameChanged);
    _game = game;
    _startCountdown();
  }

  void _startCountdown() {
    services.fx.countdown();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _countdown--);
      if (_countdown > 0) {
        services.fx.countdown();
      } else {
        services.fx.start();
      }
      if (_countdown <= 0) {
        t.cancel();
        _begin();
      }
    });
  }

  Future<void> _begin() async {
    if (_isDaily) {
      await services.records.startDaily(widget.gameDate!, widget.chosung);
      unawaited(services.reminders.refresh()); // 오늘은 했으니 연속 기록 경고를 미룬다
    }
    // 기록을 저장하는 사이 화면을 나갔으면 (카운트다운 중에는 뒤로가기가 허용됨) 시작하지 않는다
    if (!mounted) return;
    if (!_isDaily) services.practiceDeck.markPlayed(widget.chosung);
    _game!.start();
    services.usage.gameStart(daily: _isDaily);
    _focusAfterBuild();
  }

  /// 입력창이 활성화(enabled)된 뒤에 포커스를 줘야 키보드가 올라온다.
  void _focusAfterBuild() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _focus.requestFocus();
  });

  void _onGameChanged() {
    final game = _game!;
    // 마지막 목숨이 되면 부활 광고를 미리 불러둔다 (곧 보여줄 가능성이 높은 순간).
    // 이 함수는 0.1초마다 불리므로 한 판에 한 번만 요청한다 (실패했을 때 요청이 쏟아지지 않게).
    if (!_revivePreloadRequested && game.phase == GamePhase.playing && game.lives == 1 && _reviveWorthOffering) {
      _revivePreloadRequested = true;
      services.ads.preload(_revivePlacement);
    }
    if (game.phase == GamePhase.playing) {
      final secs = (game.remaining.inMilliseconds / 1000).ceil();
      if (secs <= _tickFromSecond && secs > 0 && secs != _lastTickSecond) {
        _lastTickSecond = secs;
        services.fx.tick();
      }
    }
    if (game.phase == GamePhase.over && !_finishing) {
      _finishing = true;
      _onOver();
    }
    setState(() {});
  }

  Future<void> _onOver() async {
    final game = _game!;
    services.fx.big();
    _focus.unfocus();

    // "그만할까요?" 창이 떠 있는 동안 시간이 끝날 수 있다. 그 창을 먼저 닫지 않으면
    // 아래 pushReplacement가 게임 화면이 아니라 그 창을 결과 화면으로 바꿔서, 끝난 게임 화면이 뒤에 남는다.
    final thisRoute = ModalRoute.of(context);
    Navigator.of(context).popUntil((r) => r == thisRoute);

    // 목숨이 다 떨어지면 한 번 부활 기회 (보상형 광고).
    // 광고를 못 불러왔을 때는 다시 물어봐서 다시 시도하거나 그만둘 수 있게 한다.
    if (game.endReason == EndReason.outOfLives && _reviveWorthOffering) {
      while (true) {
        final revive = await _askRevive();
        if (!mounted) return;
        if (!revive) break;
        final result = await showRewardedAd(context, services.ads, _revivePlacement);
        if (!mounted) return;
        if (result == AdResult.earned) {
          _revived = true;
          _finishing = false;
          game.revive(extraTime: _isDaily ? Duration.zero : AppConfig.practiceReviveBonus);
          _focusAfterBuild();
          return;
        }
        if (result == AdResult.dismissed) break; // 중간에 닫았으면 그대로 끝낸다
      }
    }

    final rare = game.rareFound.length;
    services.usage.gameEnd(
      daily: _isDaily,
      score: game.score,
      common: game.found.length - rare,
      rare: rare,
      rejected: game.rejected.length,
      reason: game.endReason!.name,
      revived: _revived,
    );
    await services.records.incrementGamesPlayed();
    final newBest = _isDaily ? false : await services.records.savePractice(game.score);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultScreen(
          mode: widget.mode,
          chosung: widget.chosung,
          words: List.of(game.found),
          score: game.score,
          rejected: List.of(game.rejected),
          endReason: game.endReason!,
          puzzleNumber: widget.puzzleNumber,
          gameDate: widget.gameDate,
          newPracticeBest: newBest,
        ),
      ),
    );
  }

  Future<bool> _askRevive() async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('목숨을 다 썼어요'),
            content: Text(
              _isDaily
                  ? '광고를 보고 목숨 1개로 이어서 할까요?\n남은 시간 ${(_game!.remaining.inMilliseconds / 1000).ceil()}초'
                  : '광고를 보고 목숨 1개와 ${AppConfig.practiceReviveBonus.inSeconds}초를 더 받을까요?',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('그만하기')),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('이어하기'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _submit(String raw) {
    final game = _game!;
    if (raw.trim().isEmpty) return;
    final outcome = game.submit(raw);
    final word = raw.trim();
    switch (outcome) {
      case SubmitOutcome.correct:
        services.fx.success();
        _say('', Palette.good);
        _input.clear();
      case SubmitOutcome.notInDictionary:
        services.fx.error();
        _shake.shake();
        _say('사전에 없는 단어: $word', Palette.bad);
        _input.clear();
      case SubmitOutcome.wrongChosung:
        services.fx.soft();
        _shake.shake();
        _say('초성이 달라요 (${widget.chosung})', Palette.inkSoft);
        _input.clear();
      case SubmitOutcome.duplicate:
        services.fx.soft();
        _say('이미 입력한 단어예요', Palette.inkSoft);
        _input.clear();
      case SubmitOutcome.notTwoSyllables:
        services.fx.soft();
        _shake.shake();
        _say('2글자로 입력해 주세요', Palette.inkSoft);
      case SubmitOutcome.ignored:
        break;
    }
    if (game.phase == GamePhase.playing) _focus.requestFocus();
  }

  /// 안내 문구는 잠깐 보여주고 사라진다.
  void _say(String msg, Color color) {
    _messageTimer?.cancel();
    setState(() {
      _message = msg;
      _messageColor = color;
    });
    if (msg.isEmpty) return;
    _messageTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _message = '');
    });
  }

  Future<void> _confirmQuit() async {
    final game = _game!;
    if (game.phase != GamePhase.playing) return;
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('그만할까요?'),
        content: Text(_isDaily ? '오늘의 초성은 하루 한 번만 도전할 수 있어요. 지금까지 기록으로 끝나요.' : '이번 판은 여기서 끝나요.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('계속하기')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('그만하기')),
        ],
      ),
    );
    if (quit == true) game.quit(); // 종료 처리는 _onOver에서 결과 화면으로 이동
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _messageTimer?.cancel();
    _game?.removeListener(_onGameChanged);
    _game?.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game!;
    final playing = game.phase == GamePhase.playing;
    return PopScope(
      canPop: game.phase == GamePhase.ready, // 카운트다운 중에는 그냥 나가도 됨 (아직 기록 전)
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isDaily ? DailySchedule.title(widget.puzzleNumber) : '연습'),
          leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.maybePop(context)),
        ),
        body: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  const SizedBox(height: 8),
                  ChosungTiles(chosung: _shownChosung, size: 76),
                  const SizedBox(height: 20),
                  _StatusBar(game: game),
                  const SizedBox(height: 12),
                  Expanded(child: _FoundWords(game: game)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                    child: SizedBox(
                      height: 22,
                      child: Text(
                        _message,
                        style: TextStyle(color: _messageColor, fontWeight: FontWeight.w600, fontSize: 15),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Shake(
                      controller: _shake,
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _input,
                              focusNode: _focus,
                              enabled: playing,
                              keyboardType: TextInputType.text,
                              autocorrect: false,
                              // enableSuggestions: false는 쓰면 안 됨. 안드로이드에서 입력창이 VISIBLE_PASSWORD 타입이 되어
                              // 삼성 키보드 등에서 한글 입력이 막힌다 (Flutter TextInputPlugin.java 참고).
                              textInputAction: TextInputAction.send,
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                              decoration: InputDecoration(hintText: _shownChosung),
                              onSubmitted: _submit,
                              onEditingComplete: () {}, // 제출 후에도 키보드 유지
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 60,
                            width: 60,
                            child: FilledButton(
                              style: FilledButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(60, 60)),
                              onPressed: playing ? () => _submit(_input.text) : null,
                              child: const Icon(Icons.arrow_upward_rounded, size: 28),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (game.phase == GamePhase.ready) _CountdownOverlay(count: _countdown, chosung: _shownChosung),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final secs = (game.remaining.inMilliseconds / 1000).ceil();
    final urgent = secs <= 10 && game.phase == GamePhase.playing;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < game.maxLives; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: Icon(
                      i < game.lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      key: ValueKey(i < game.lives),
                      color: i < game.lives ? Palette.bad : Palette.line,
                      size: 26,
                    ),
                  ),
                ),
              const Spacer(),
              Text(
                '${game.score}점',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Palette.ink),
              ),
              const SizedBox(width: 16),
              Text(
                '$secs초',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: urgent ? Palette.bad : Palette.inkSoft,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: game.remainingRatio.clamp(0, 1),
              minHeight: 8,
              backgroundColor: Palette.line,
              color: urgent ? Palette.bad : Palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _FoundWords extends StatelessWidget {
  const _FoundWords({required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    if (game.found.isEmpty) {
      return const Center(
        child: Text(
          '생각나는 단어를 마구 입력하세요!\n사전에 없는 단어는 목숨이 줄어요',
          textAlign: TextAlign.center,
          style: TextStyle(color: Palette.inkSoft, fontSize: 15, height: 1.5),
        ),
      );
    }
    final words = game.found.reversed.toList(); // 최신 단어가 앞에
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        alignment: WrapAlignment.center, // 칩이 한쪽으로 쏠려 보이지 않게
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final w in words)
            WordChip(
              key: ValueKey(w),
              word: w,
              animate: true,
              style: game.dictionary.isCommon(game.chosung, w) ? WordChipStyle.found : WordChipStyle.rare,
            ),
        ],
      ),
    );
  }
}

class _CountdownOverlay extends StatelessWidget {
  const _CountdownOverlay({required this.count, required this.chosung});

  final int count;
  final String chosung;

  @override
  Widget build(BuildContext context) {
    // 연습은 초성을 크게 보여줘서 미리 생각할 시간을 주고, 오늘의 초성은 가린 채로 센다
    return Positioned.fill(
      child: ColoredBox(
        color: Palette.paper,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChosungTiles(chosung: chosung, size: 96),
              const SizedBox(height: 40),
              SizedBox(
                height: 110,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  // 이전 숫자는 바로 지워서 두 숫자가 겹쳐 보이지 않게
                  layoutBuilder: (current, previous) => current ?? const SizedBox.shrink(),
                  child: Text(
                    count > 0 ? '$count' : '시작!',
                    key: ValueKey(count),
                    style: const TextStyle(fontSize: 88, fontWeight: FontWeight.w900, color: Palette.ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
