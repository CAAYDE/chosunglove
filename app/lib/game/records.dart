import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'daily_schedule.dart';

class DailyRecord {
  DailyRecord({required this.chosung, required this.words});

  final String chosung;
  final List<String> words;

  int get score => words.length;

  Map<String, dynamic> toJson() => {'c': chosung, 'w': words};

  static DailyRecord fromJson(Map<String, dynamic> j) =>
      DailyRecord(chosung: j['c'] as String, words: (j['w'] as List).cast<String>());
}

/// 로컬 기록: 오늘의 초성 결과, 연속 참여(스트릭), 연습 최고 기록.
class Records {
  Records(this._prefs);

  final SharedPreferences _prefs;

  static Future<Records> load() async => Records(await SharedPreferences.getInstance());

  static String _dailyKey(DateTime gameDate) => 'daily_${DailySchedule.dateKey(gameDate)}';
  static String _submittedKey(DateTime gameDate) => 'daily_submitted_${DailySchedule.dateKey(gameDate)}';
  static final _dateKeyPattern = RegExp(r'^daily_(submitted_)?(\d{4})-(\d{2})-(\d{2})$');
  static const _lastDailyKey = 'daily_last';
  static const _streakKey = 'daily_streak';
  static const _bestStreakKey = 'daily_best_streak';
  static const _practiceBestKey = 'practice_best';
  static const _gamesPlayedKey = 'games_played';

  DailyRecord? dailyFor(DateTime gameDate) {
    final raw = _prefs.getString(_dailyKey(gameDate));
    return raw == null ? null : DailyRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  bool hasPlayed(DateTime gameDate) => _prefs.containsKey(_dailyKey(gameDate));

  /// 개발용: 오늘의 초성 기록 삭제 (디버그 빌드에서만 호출). 스트릭은 그대로 둔다.
  Future<void> debugClearDaily(DateTime gameDate) async {
    await _prefs.remove(_dailyKey(gameDate));
    await _prefs.remove(_submittedKey(gameDate));
  }

  /// 그날 점수를 랭킹에 올렸는지.
  bool isSubmitted(DateTime gameDate) => _prefs.getBool(_submittedKey(gameDate)) ?? false;

  Future<void> markSubmitted(DateTime gameDate) => _prefs.setBool(_submittedKey(gameDate), true);

  /// 오래된 날짜별 기록(점수, 제출 표시)을 지운다. 저장 항목이 끝없이 늘지 않게 앱 시작 때 한 번 부른다.
  Future<void> pruneOldDaily(DateTime today, {int keepDays = 60}) async {
    for (final key in _prefs.getKeys().toList()) {
      final m = _dateKeyPattern.firstMatch(key);
      if (m == null) continue;
      final date = DateTime.utc(int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!));
      if (today.difference(date).inDays > keepDays) await _prefs.remove(key);
    }
  }

  /// 오늘의 초성 시작 시 바로 호출 → 중간에 앱을 꺼도 "참여함"으로 처리 (하루 1회 규칙).
  Future<void> startDaily(DateTime gameDate, String chosung) async {
    if (hasPlayed(gameDate)) return;
    await saveDaily(gameDate, DailyRecord(chosung: chosung, words: const []));
    await _updateStreak(gameDate);
  }

  Future<void> saveDaily(DateTime gameDate, DailyRecord record) =>
      _prefs.setString(_dailyKey(gameDate), jsonEncode(record.toJson()));

  Future<void> _updateStreak(DateTime gameDate) async {
    final last = _prefs.getString(_lastDailyKey);
    final yesterday = DailySchedule.dateKey(gameDate.subtract(const Duration(days: 1)));
    final streak = last == yesterday ? (_prefs.getInt(_streakKey) ?? 0) + 1 : 1;
    await _prefs.setString(_lastDailyKey, DailySchedule.dateKey(gameDate));
    await _prefs.setInt(_streakKey, streak);
    if (streak > bestStreak) await _prefs.setInt(_bestStreakKey, streak);
  }

  /// 현재 이어지고 있는 스트릭 (어제나 오늘 참여했을 때만 유효).
  int currentStreak(DateTime gameDate) {
    final last = _prefs.getString(_lastDailyKey);
    final today = DailySchedule.dateKey(gameDate);
    final yesterday = DailySchedule.dateKey(gameDate.subtract(const Duration(days: 1)));
    if (last == today || last == yesterday) return _prefs.getInt(_streakKey) ?? 0;
    return 0;
  }

  int get bestStreak => _prefs.getInt(_bestStreakKey) ?? 0;

  int get practiceBest => _prefs.getInt(_practiceBestKey) ?? 0;

  /// 새 최고 기록이면 true.
  Future<bool> savePractice(int score) async {
    if (score <= practiceBest) return false;
    await _prefs.setInt(_practiceBestKey, score);
    return true;
  }

  int get gamesPlayed => _prefs.getInt(_gamesPlayedKey) ?? 0;

  Future<void> incrementGamesPlayed() => _prefs.setInt(_gamesPlayedKey, gamesPlayed + 1);
}
