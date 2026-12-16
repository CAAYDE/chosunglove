import 'dart:convert';

import 'package:flutter/services.dart';

/// 오늘의 초성 일정표 (tools/build_schedule.py가 생성한 assets/data/schedule.json).
///
/// 날짜 기준은 UTC-7. 구글 플레이 게임즈 일간 리더보드가 UTC-7 자정(한국 시간 오후 4시)에
/// 초기화되므로 초성 교체도 같은 시각에 맞춘다. 기기 시간대와 무관하게 모두 같은 초성을 받는다.
class DailySchedule {
  DailySchedule({required this.epoch, required this.list}) : assert(list.isNotEmpty);

  /// 1번 초성이 나오는 게임 날짜 (UTC 자정으로 표현).
  final DateTime epoch;
  final List<String> list;

  static const Duration _offset = Duration(hours: 7);

  static Future<DailySchedule> load() async {
    final raw = await rootBundle.loadString('assets/data/schedule.json');
    return parse(raw);
  }

  static DailySchedule parse(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final p = (json['epoch'] as String).split('-').map(int.parse).toList();
    return DailySchedule(epoch: DateTime.utc(p[0], p[1], p[2]), list: (json['list'] as List).cast<String>());
  }

  /// 지금이 어느 "게임 날짜"인지 (UTC-7 기준 날짜를 UTC 자정으로 표현).
  static DateTime gameDate([DateTime? now]) {
    final t = (now ?? DateTime.now()).toUtc().subtract(_offset);
    return DateTime.utc(t.year, t.month, t.day);
  }

  /// [gameDate]의 초성이 열리는 시각 (UTC).
  static DateTime opensAt(DateTime gameDate) => gameDate.add(_offset);

  /// 다음 초성 공개까지 남은 시간.
  static Duration untilNext([DateTime? now]) {
    final nowUtc = (now ?? DateTime.now()).toUtc();
    final nextReset = opensAt(gameDate(nowUtc).add(const Duration(days: 1)));
    return nextReset.difference(nowUtc);
  }

  /// 저장, 비교용 날짜 키 (예: 2026-12-13).
  static String dateKey(DateTime gameDate) =>
      '${gameDate.year.toString().padLeft(4, '0')}-${gameDate.month.toString().padLeft(2, '0')}-${gameDate.day.toString().padLeft(2, '0')}';

  int _dayIndex(DateTime gameDate) => gameDate.difference(epoch).inDays;

  /// 공유 문구 등에 쓰는 회차 번호 (epoch = 1회). epoch 이전이면 1 이하가 될 수 있다.
  int puzzleNumber(DateTime gameDate) => _dayIndex(gameDate) + 1;

  /// 화면, 공유용 제목. 1회차 이전(출시 전 테스트)에는 번호를 숨긴다.
  static String title(int? number) => number != null && number >= 1 ? '오늘의 초성 #$number' : '오늘의 초성';

  String chosungFor(DateTime gameDate) {
    final n = list.length;
    return list[((_dayIndex(gameDate) % n) + n) % n];
  }
}
