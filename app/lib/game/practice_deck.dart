import 'dart:async';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// 연습 모드 초성 카드 덱. 섞어 둔 순서대로 한 장씩 쓰고, 다 쓰면 다시 섞는다.
///
/// - 한 바퀴를 도는 동안 같은 초성이 다시 나오지 않는다. 순서는 기기에 저장해서 앱을 껐다 켜도 이어진다.
/// - 카드는 **게임이 시작될 때** 쓴 것으로 친다 ([markPlayed]). 카운트다운에서 나가면 다음에 같은 초성이 나온다.
/// - 오늘의 초성은 버리지 않고 뒤로 미룬다. 연습으로 놓친 단어를 미리 보면 랭킹이 불공정해진다.
/// - 첫 자음이 같은 초성은 되도록 연달아 내지 않는다 (ㄱㅅ 다음 ㄱㅈ은 같은 초성처럼 느껴진다).
/// - 초성 목록이 바뀌면 늘어난 초성은 남은 덱에 섞어 넣고, 없어진 초성은 뺀다.
class PracticeDeck {
  PracticeDeck(this._prefs, List<String> chosungs, {Random? random})
    : assert(chosungs.isNotEmpty),
      _all = chosungs.toSet().toList(),
      _random = random ?? Random() {
    _load();
  }

  static const _remainingKey = 'practice_deck_remaining';
  static const _usedKey = 'practice_deck_used';
  static const _lastKey = 'practice_deck_last';

  /// 다시 섞을 때, 최근에 한 초성은 적어도 이만큼 뒤에 나온다 (목록이 짧으면 목록의 1/3).
  static const _reshuffleGap = 20;

  final SharedPreferences _prefs;
  final List<String> _all;
  final Random _random;

  /// 아직 안 쓴 카드 (앞에서부터 쓴다).
  late List<String> _remaining;

  /// 이번 바퀴에 쓴 카드 (쓴 순서).
  late List<String> _used;
  String? _last;

  void _load() {
    final known = _all.toSet();
    _last = _prefs.getString(_lastKey);
    _used = (_prefs.getStringList(_usedKey) ?? const []).where(known.contains).toSet().toList();
    final saved = _prefs.getStringList(_remainingKey);
    if (saved == null) {
      _remaining = _arrange(_all, after: _last);
      _save();
      return;
    }
    _remaining = saved.where((c) => known.contains(c) && !_used.contains(c)).toSet().toList();
    final added = known.difference({..._remaining, ..._used});
    for (final c in added) {
      _remaining.insert(_random.nextInt(_remaining.length + 1), c);
    }
    if (added.isNotEmpty || _remaining.length != saved.length) _save();
  }

  /// 다음 연습 초성. [markPlayed]를 부르기 전까지는 몇 번을 불러도 같은 초성이다.
  /// [today]는 오늘의 초성 (내지 않는다).
  String next({required String today}) {
    final card = _pick(today);
    if (card != null) return card;
    _reshuffle();
    return _pick(today) ?? today; // 초성이 하나뿐인 경우의 안전장치
  }

  String? _pick(String today) {
    String? fallback;
    for (final c in _remaining) {
      if (c == today) continue;
      if (_last == null || c[0] != _last![0]) return c;
      fallback ??= c;
    }
    return fallback;
  }

  /// 이 초성으로 연습 게임이 시작됐다. 이번 바퀴에는 다시 나오지 않는다.
  void markPlayed(String chosung) {
    if (_remaining.remove(chosung)) _used.add(chosung);
    _last = chosung;
    _save();
  }

  void _reshuffle() {
    final gap = min(_reshuffleGap, _all.length ~/ 3);
    final recent = _used.skip(max(0, _used.length - gap)).toSet();
    final fresh = _all.where((c) => !recent.contains(c)).toList()..shuffle(_random);
    final front = _arrange(fresh.take(gap).toList(), after: _last);
    final back = _arrange([...fresh.skip(gap), ...recent], after: front.isEmpty ? _last : front.last);
    _remaining = [...front, ...back];
    _used = [];
    _save();
  }

  /// 무작위로 섞되 첫 자음이 같은 카드가 붙지 않게 늘어놓는다. [after]는 바로 앞에 나온 초성.
  List<String> _arrange(List<String> cards, {String? after}) {
    final rest = [...cards]..shuffle(_random);
    final counts = <String, int>{};
    for (final c in rest) {
      counts[c[0]] = (counts[c[0]] ?? 0) + 1;
    }
    final result = <String>[];
    var previous = after?[0];
    while (rest.isNotEmpty) {
      // 한 자음이 남은 카드의 절반을 넘으면 지금 써야 끝에 몰리지 않는다
      final crowded = counts.entries.where((e) => e.key != previous && e.value * 2 > rest.length);
      var index = crowded.isNotEmpty
          ? rest.indexWhere((c) => c[0] == crowded.first.key)
          : rest.indexWhere((c) => c[0] != previous);
      if (index < 0) index = 0; // 같은 자음만 남음
      final card = rest.removeAt(index);
      counts[card[0]] = counts[card[0]]! - 1;
      previous = card[0];
      result.add(card);
    }
    return result;
  }

  /// 저장을 기다리지 않는다 (게임 시작을 늦추지 않게). 저장에 실패해도 이번 실행 동안은 순서가 유지된다.
  void _save() {
    unawaited(
      Future.wait([
        _prefs.setStringList(_remainingKey, _remaining),
        _prefs.setStringList(_usedKey, _used),
        if (_last != null) _prefs.setString(_lastKey, _last!),
      ]).then((_) {}, onError: (Object _) {}),
    );
  }
}
