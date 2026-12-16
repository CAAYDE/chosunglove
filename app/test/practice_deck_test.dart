import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:chosung_game/game/practice_deck.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  final all = ((jsonDecode(File('assets/data/schedule.json').readAsStringSync()) as Map)['list'] as List)
      .cast<String>();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  PracticeDeck deck({List<String>? list, int seed = 1}) => PracticeDeck(prefs, list ?? all, random: Random(seed));

  List<String> play(PracticeDeck d, int n, {required String today}) => [
    for (var i = 0; i < n; i++)
      () {
        final c = d.next(today: today);
        d.markPlayed(c);
        return c;
      }(),
  ];

  test('한 바퀴 동안 같은 초성이 다시 나오지 않고, 오늘의 초성은 나오지 않는다', () async {
    for (var seed = 0; seed < 30; seed++) {
      await prefs.clear();
      final today = all[seed];
      final played = play(deck(seed: seed), all.length - 1, today: today);
      expect(played.toSet(), all.toSet()..remove(today));
    }
  });

  test('첫 자음이 같은 초성이 연달아 나오지 않는다 (오늘의 초성을 미루는 자리 포함)', () async {
    var adjacent = 0;
    for (var seed = 0; seed < 100; seed++) {
      await prefs.clear();
      final played = play(deck(seed: seed), all.length * 2, today: all[seed % all.length]);
      for (var i = 1; i < played.length; i++) {
        if (played[i][0] == played[i - 1][0]) adjacent++;
      }
    }
    // 바퀴 끝에 한 자음만 남는 드문 경우만 허용 (전체 25,000여 번 중 0.1% 미만)
    expect(adjacent, lessThan(25));
  });

  test('다시 섞어도 최근에 한 초성은 바로 나오지 않는다', () async {
    for (var seed = 0; seed < 30; seed++) {
      await prefs.clear();
      final today = all[seed];
      final lap = all.length - 1;
      final played = play(deck(seed: seed), lap * 2, today: today);
      final recent = played.sublist(lap - 15, lap).toSet();
      expect(played.sublist(lap, lap + 15).toSet().intersection(recent), isEmpty);
      expect(played.sublist(lap).toSet().length, lap, reason: '두 번째 바퀴도 겹치지 않는다');
    }
  });

  test('시작하지 않고 나가면 같은 초성이 다시 나온다 (앱을 다시 켜도)', () {
    final d = deck();
    final first = d.next(today: all.first);
    expect(d.next(today: all.first), first);
    expect(deck(seed: 99).next(today: all.first), first);
    d.markPlayed(first);
    expect(d.next(today: all.first), isNot(first));
  });

  test('앱을 껐다 켜도 이어진다', () {
    final today = all.first;
    final before = play(deck(), 60, today: today);
    final after = play(deck(seed: 2), all.length - 1 - 60, today: today);
    expect({...before, ...after}.length, all.length - 1);
  });

  test('미뤄 둔 오늘의 초성은 날짜가 바뀌면 같은 바퀴 안에 나온다', () {
    final d = deck();
    final before = play(d, 50, today: all[0]);
    final tomorrow = before.first; // 이미 쓴 초성이 내일의 초성
    final after = play(d, all.length - 50, today: tomorrow);
    expect(after, contains(all[0]));
    expect({...before, ...after}.length, all.length);
  });

  test('초성이 늘어나면 남은 덱에 들어가고, 이미 한 초성은 다시 나오지 않는다', () {
    const today = '없음';
    final old = all.sublist(0, 100);
    final before = play(deck(list: old), 40, today: today);
    final after = play(deck(), all.length - 40, today: today);
    expect(after.toSet().intersection(before.toSet()), isEmpty);
    expect({...before, ...after}, all.toSet());
  });

  test('목록에서 없어진 초성은 나오지 않는다', () {
    play(deck(), 10, today: all.first);
    final fewer = all.sublist(50);
    expect(play(deck(list: fewer), 200, today: fewer.first).every(fewer.contains), isTrue);
  });

  test('초성이 아주 적어도 멈추지 않는다', () {
    expect(play(deck(list: ['ㄱㅅ', 'ㅂㄷ', 'ㅅㄹ']), 10, today: 'ㄱㅅ').contains('ㄱㅅ'), isFalse);
  });

  test('초성이 하나뿐이면 그것을 낸다', () {
    expect(play(deck(list: ['ㄱㅅ']), 3, today: 'ㄱㅅ'), ['ㄱㅅ', 'ㄱㅅ', 'ㄱㅅ']);
  });
}
