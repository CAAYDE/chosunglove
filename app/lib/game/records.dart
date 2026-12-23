import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'daily_schedule.dart';

class DailyRecord {
  DailyRecord({required this.chosung, required this.words, this.rejected = const [], int? score})
    : score = score ?? words.length;

  final String chosung;
  final List<String> words;

  /// 사전에 없다고 나온 단어. 1.1까지의 기록에는 없다.
  final List<String> rejected;

  /// 그 판을 할 때의 점수. 단어 하나가 무조건 1점이던 1.1까지의 기록에는 없어서 단어 수로 읽는다
  /// (다시 계산하면 이미 랭킹에 올라간 점수와 달라진다).
  final int score;

  Map<String, dynamic> toJson() => {'c': chosung, 'w': words, 's': score, if (rejected.isNotEmpty) 'r': rejected};

  static DailyRecord fromJson(Map<String, dynamic> j) => DailyRecord(
    chosung: j['c'] as String,
    words: (j['w'] as List).cast<String>(),
    rejected: ((j['r'] as List?) ?? const []).cast<String>(),
    score: j['s'] as int?,
  );
}

/// 오늘의 초성에 참여하면서 생긴 보호권 변화.
class StreakEvent {
  const StreakEvent({required this.streak, required this.shieldsUsed, required this.shieldEarned});

  final int streak;
  final int shieldsUsed;
  final bool shieldEarned;
}

/// 잔디 한 칸의 상태. [pending]은 아직 하지 않은 오늘.
enum StreakDayKind { played, shield, missed, pending }

/// 잔디에 표시할 하루.
class StreakDay {
  const StreakDay(this.date, this.kind, {this.chosung = '', this.score = 0});

  final DateTime date;
  final StreakDayKind kind;
  final String chosung;
  final int score;

  /// 색이 진해지는 점수.
  static const levelFrom = [0, 1, 6, 12];

  /// 색 단계. 참여하지 않은 날은 null.
  int? get level => kind == StreakDayKind.played ? levelFrom.lastIndexWhere((from) => score >= from) : null;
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
  static const _shieldsKey = 'streak_shields';
  static const _streakEventKey = 'streak_event';
  static const _shieldChargedKey = 'streak_shield_charged';
  static const _shieldDaysKey = 'streak_shield_days';

  /// 연속 보호권: 하루 쉬면 자동으로 1개를 써서 연속 기록을 지킨다.
  /// 처음에 1개 (1.0에서 업데이트한 사람도), [shieldEveryDays]일 연속마다 1개, 최대 [maxShields]개.
  /// 광고를 보면 하루에 1개를 채울 수 있다 ([chargeShield]).
  static const initialShields = 1;
  static const maxShields = 2;
  static const shieldEveryDays = 7;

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
  /// 잔디에 쓰므로 1년 넘게 남긴다.
  Future<void> pruneOldDaily(DateTime today, {int keepDays = 400}) async {
    final oldest = DailySchedule.dateKey(today.subtract(Duration(days: keepDays)));
    final shields = _prefs.getStringList(_shieldDaysKey);
    if (shields != null && shields.any((d) => d.compareTo(oldest) < 0)) {
      await _prefs.setStringList(_shieldDaysKey, shields.where((d) => d.compareTo(oldest) >= 0).toList());
    }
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

  /// 마지막으로 참여한 날과 [gameDate] 사이에 빠진 날 수 (어제나 오늘 했으면 0). 참여한 적이 없으면 null.
  int? _missedDays(DateTime gameDate) {
    final last = _prefs.getString(_lastDailyKey);
    if (last == null) return null;
    final gap = gameDate.difference(DateTime.parse('${last}T00:00:00Z')).inDays;
    return max(0, gap - 1); // 기기 시계를 되돌려 gap이 음수여도 연속 기록은 깨지 않는다
  }

  /// 오늘의 초성을 시작할 때 한 번. 빠진 날이 있으면 보호권을 그 수만큼 쓰고 이어 간다.
  /// 보호권이 모자라면 쓰지 않고 1일부터 다시 시작한다. 쉰 날은 연속 일수에 더하지 않는다.
  Future<void> _updateStreak(DateTime gameDate) async {
    final missed = _missedDays(gameDate);
    final kept = missed != null && missed <= _shields;
    final streak = kept ? (_prefs.getInt(_streakKey) ?? 0) + 1 : 1;
    final used = kept ? missed : 0;
    final earned = streak % shieldEveryDays == 0 && _shields - used < maxShields;

    if (used > 0) {
      // 마지막 사건을 덮어쓰기 전에 읽어야 1.1에서 쓴 날도 남는다
      await _prefs.setStringList(_shieldDaysKey, [..._shieldDays, ..._daysBefore(gameDate, used)]);
    }
    await _prefs.setInt(_shieldsKey, _shields - used + (earned ? 1 : 0));
    await _prefs.setString(_lastDailyKey, DailySchedule.dateKey(gameDate));
    await _prefs.setInt(_streakKey, streak);
    await _prefs.setString(_streakEventKey, '${DailySchedule.dateKey(gameDate)}|$streak|$used|${earned ? 1 : 0}');
    if (streak > bestStreak) await _prefs.setInt(_bestStreakKey, streak);
  }

  int get _shields => (_prefs.getInt(_shieldsKey) ?? initialShields).clamp(0, maxShields);

  /// 현재 이어지고 있는 스트릭. 빠진 날이 있어도 보호권으로 막을 수 있으면 아직 이어지는 것으로 본다.
  int currentStreak(DateTime gameDate) {
    final missed = _missedDays(gameDate);
    if (missed == null || missed > _shields) return 0;
    return _prefs.getInt(_streakKey) ?? 0;
  }

  /// 빠진 날을 막는 데 쓰이고 있는 보호권 수. 오늘의 초성을 시작하면 실제로 차감된다.
  int shieldsInUse(DateTime gameDate) => currentStreak(gameDate) == 0 ? 0 : _missedDays(gameDate)!;

  /// 남은 보호권 수 ([shieldsInUse]는 뺀 값).
  int shieldsLeft(DateTime gameDate) => _shields - shieldsInUse(gameDate);

  /// 광고로 보호권을 채울 수 있는지. 하루에 1개, 가득 차 있으면 안 된다.
  bool canChargeShield(DateTime gameDate) =>
      _shields < maxShields && _prefs.getString(_shieldChargedKey) != DailySchedule.dateKey(gameDate);

  /// 보호권 1개를 채운다 (광고를 끝까지 본 뒤). 채웠으면 true.
  /// 앞으로 쉴 날을 위한 것이라, 이미 끊긴 연속 기록은 되살리지 않는다.
  Future<bool> chargeShield(DateTime gameDate) async {
    if (!canChargeShield(gameDate)) return false;
    final missed = _missedDays(gameDate);
    if (missed != null && missed > _shields) await _prefs.remove(_lastDailyKey);
    await _prefs.setInt(_shieldsKey, _shields + 1);
    await _prefs.setString(_shieldChargedKey, DailySchedule.dateKey(gameDate));
    return true;
  }

  /// [gameDate]에 참여하면서 보호권을 쓰거나 받았으면 그 내용. 아무 일도 없었으면 null.
  StreakEvent? streakEventFor(DateTime gameDate) {
    final parts = _prefs.getString(_streakEventKey)?.split('|');
    if (parts == null || parts.length != 4 || parts[0] != DailySchedule.dateKey(gameDate)) return null;
    final event = StreakEvent(
      streak: int.parse(parts[1]),
      shieldsUsed: int.parse(parts[2]),
      shieldEarned: parts[3] == '1',
    );
    return event.shieldsUsed > 0 || event.shieldEarned ? event : null;
  }

  /// [gameDate] 바로 앞 [count]일의 날짜 키.
  static List<String> _daysBefore(DateTime gameDate, int count) => [
    for (var i = count; i >= 1; i--) DailySchedule.dateKey(gameDate.subtract(Duration(days: i))),
  ];

  /// 보호권으로 넘긴 날. 1.1은 마지막으로 쓴 것만 남겨서, 목록이 없으면 거기서 읽는다.
  Set<String> get _shieldDays {
    final saved = _prefs.getStringList(_shieldDaysKey);
    if (saved != null) return saved.toSet();
    final parts = _prefs.getString(_streakEventKey)?.split('|');
    if (parts == null || parts.length != 4) return {};
    return _daysBefore(DateTime.parse('${parts[0]}T00:00:00Z'), int.parse(parts[2])).toSet();
  }

  /// [today]까지 최근 [count]일. 오래된 날부터.
  List<StreakDay> recentDays(DateTime today, int count) {
    final shields = {..._shieldDays, ..._daysBefore(today, shieldsInUse(today))};
    return [
      for (var i = count - 1; i >= 0; i--)
        if (today.subtract(Duration(days: i)) case final date)
          if (dailyFor(date) case final record?)
            StreakDay(date, StreakDayKind.played, chosung: record.chosung, score: record.score)
          else if (i == 0)
            StreakDay(date, StreakDayKind.pending)
          else if (shields.contains(DailySchedule.dateKey(date)))
            StreakDay(date, StreakDayKind.shield)
          else
            StreakDay(date, StreakDayKind.missed),
    ];
  }

  /// 화면 전체로 축하하는 날: 7일마다(보호권을 받는 날), 30일, 100일마다.
  static bool isMilestone(int streak) =>
      streak > 0 && (streak % shieldEveryDays == 0 || streak == 30 || streak % 100 == 0);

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
