import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'hangul.dart';
import 'word_dictionary.dart';

enum GamePhase { ready, playing, over }

enum EndReason { timeUp, outOfLives, quit }

enum SubmitOutcome {
  /// 정답. 흔한 단어 +1점, 희귀 단어 +2점
  correct,

  /// 2글자 한글이 아님. 벌칙 없음
  notTwoSyllables,

  /// 초성이 다름 (오타일 가능성이 높음). 벌칙 없음
  wrongChosung,

  /// 이미 입력한 단어. 벌칙 없음
  duplicate,

  /// 초성은 맞지만 사전에 없음. 목숨 -1
  notInDictionary,

  /// 게임 중이 아님
  ignored,
}

/// 단어 대기 한 판의 규칙과 상태.
class GameController extends ChangeNotifier {
  GameController({
    required this.chosung,
    required this.dictionary,
    this.duration = const Duration(seconds: 60),
    this.maxLives = 3,
    this.onRecordChanged,
  }) : lives = maxLives;

  final String chosung;
  final WordDictionary dictionary;
  final Duration duration;
  final int maxLives;

  /// 정답이나 없는 단어가 추가될 때마다 호출 (오늘의 초성은 중간 종료 대비로 바로 저장).
  final void Function(List<String> found, List<String> rejected)? onRecordChanged;

  static const int wordLength = 2;

  GamePhase phase = GamePhase.ready;
  EndReason? endReason;
  int lives;
  final List<String> found = [];

  /// 사전에 없다고 나온 단어 (겹치면 한 번만). 결과 화면에서 보여주고 제보받는다.
  final List<String> rejected = [];

  // clock 패키지의 스톱워치: 앱에서는 실제 시계, 테스트에서는 빨리 감을 수 있는 가짜 시계를 따른다
  final Stopwatch _stopwatch = clock.stopwatch();
  Duration _bonusTime = Duration.zero;
  Timer? _ticker;

  int get score => dictionary.scoreOf(chosung, found);

  Duration get remaining {
    final left = duration + _bonusTime - _stopwatch.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  double get remainingRatio => remaining.inMilliseconds / duration.inMilliseconds;

  List<String> get rareFound => found.where((w) => !dictionary.isCommon(chosung, w)).toList();

  void start() {
    if (phase != GamePhase.ready) return;
    phase = GamePhase.playing;
    _stopwatch.start();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    notifyListeners();
  }

  void _tick() {
    if (remaining == Duration.zero) {
      _end(EndReason.timeUp);
    } else {
      notifyListeners();
    }
  }

  SubmitOutcome submit(String raw) {
    if (phase != GamePhase.playing) return SubmitOutcome.ignored;
    final word = normalizeInput(raw);

    if (!isHangulWord(word, wordLength)) return SubmitOutcome.notTwoSyllables;
    if (toChoseong(word) != chosung) return SubmitOutcome.wrongChosung;
    if (found.contains(word)) return SubmitOutcome.duplicate;

    if (!dictionary.isValid(chosung, word)) {
      if (!rejected.contains(word)) {
        rejected.add(word);
        _notifyRecord();
      }
      lives--;
      if (lives <= 0) {
        lives = 0;
        _end(EndReason.outOfLives);
      } else {
        notifyListeners();
      }
      return SubmitOutcome.notInDictionary;
    }

    found.add(word);
    _notifyRecord();
    notifyListeners();
    return SubmitOutcome.correct;
  }

  void _notifyRecord() => onRecordChanged?.call(List.unmodifiable(found), List.unmodifiable(rejected));

  /// 부활 (보상형 광고 보상). 목숨 1개를 채우고 남은 시간에 [extraTime]을 더해 이어서 진행.
  /// 목숨이 다 떨어져 끝났을 때만 동작한다 (시간 종료, 중간 종료는 부활 불가).
  void revive({Duration extraTime = Duration.zero}) {
    if (phase != GamePhase.over || endReason != EndReason.outOfLives) return;
    lives = 1;
    _bonusTime += extraTime;
    endReason = null;
    phase = GamePhase.playing;
    _stopwatch.start();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
    notifyListeners();
  }

  void _end(EndReason reason) {
    if (phase == GamePhase.over) return;
    _stopwatch.stop();
    _ticker?.cancel();
    phase = GamePhase.over;
    endReason = reason;
    notifyListeners();
  }

  /// 사용자가 중간에 나갈 때.
  void quit() => _end(EndReason.quit);

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
