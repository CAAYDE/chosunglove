import 'dart:io';

import 'package:chosung_game/app_scope.dart';
import 'package:chosung_game/core/ads/ad_gate.dart';
import 'package:chosung_game/core/analytics/usage_log.dart';
import 'package:chosung_game/core/feedback/feedback.dart';
import 'package:chosung_game/core/leaderboard/leaderboard_service.dart';
import 'package:chosung_game/core/notifications/notification_gate.dart';
import 'package:chosung_game/core/report/word_report_gate.dart';
import 'package:chosung_game/core/review/review_prompter.dart';
import 'package:chosung_game/core/settings/app_settings.dart';
import 'package:chosung_game/core/update/update_gate.dart';
import 'package:chosung_game/core/update/update_prompter.dart';
import 'package:chosung_game/game/daily_reminders.dart';
import 'package:chosung_game/game/daily_schedule.dart';
import 'package:chosung_game/game/daily_score_submitter.dart';
import 'package:chosung_game/game/practice_deck.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:chosung_game/game/word_meanings.dart';
import 'package:chosung_game/game/word_reporter.dart';
import 'package:chosung_game/screens/game_screen.dart';
import 'package:chosung_game/screens/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeUsageGate implements UsageGate {
  final collecting = <bool>[];
  final sent = <(String, Map<String, Object>)>[];
  bool broken = false;

  @override
  bool get available => true;

  @override
  Future<void> setCollecting(bool on) async => collecting.add(on);

  @override
  Future<void> send(String name, Map<String, Object> params) async {
    if (broken) throw const SocketException('끊김');
    sent.add((name, params));
  }
}

void main() {
  late FakeUsageGate gate;
  late SharedPreferences prefs;
  late AppSettings settings;

  AppServices build({UsageLog? usage}) {
    final records = Records(prefs);
    final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());
    return AppServices(
      dictionary: WordDictionary.parse(File('assets/data/dict.json').readAsStringSync()),
      meanings: WordMeanings.fromMap(const {}),
      schedule: schedule,
      practiceDeck: PracticeDeck(prefs, schedule.list),
      records: records,
      settings: settings,
      fx: Fx(settings, loadSounds: false),
      ads: const NoAdGate(),
      review: ReviewPrompter(prefs),
      leaderboard: const NoLeaderboardService(),
      dailySubmitter: DailyScoreSubmitter(records: records, leaderboard: const NoLeaderboardService()),
      reminders: DailyReminders(prefs, records: records, gate: const NoNotificationGate()),
      updates: UpdatePrompter(prefs, gate: const NoUpdateGate()),
      wordReports: WordReporter(prefs, gate: const NoWordReportGate(), appVersion: () async => ''),
      usage: usage,
    );
  }

  Future<void> show(WidgetTester tester, AppServices services, Widget home) => tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(home: home),
    ),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    settings = AppSettings(prefs);
    gate = FakeUsageGate();
  });

  test('준비되기 전에는 보내지 않는다', () async {
    final log = UsageLog(settings, gate: gate);
    log.gameStart(daily: true);
    expect(gate.sent, isEmpty);
    await log.start();
    log.gameStart(daily: true);
    expect(gate.sent.single.$1, 'game_start');
    expect(gate.sent.single.$2, {'mode': 'daily'});
  });

  test('끄면 수집도 멈추고, 다음 실행에도 꺼져 있다', () async {
    final log = UsageLog(settings, gate: gate);
    await log.start();
    await log.setOn(false);
    log.gameStart(daily: false);
    expect(gate.sent, isEmpty);

    final next = UsageLog(AppSettings(prefs), gate: gate);
    await next.start();
    next.gameStart(daily: false);
    expect(gate.sent, isEmpty);
    expect(gate.collecting, [true, false, false]);
  });

  test('보내기에 실패해도 오류가 새어 나오지 않는다', () async {
    final log = UsageLog(settings, gate: gate..broken = true);
    await log.start();
    log.gameStart(daily: false);
    await pumpEventQueue();
    expect(gate.sent, isEmpty);
  });

  testWidgets('한 판의 시작과 끝을 보내고, 입력한 단어는 넣지 않는다', (tester) async {
    final log = UsageLog(settings, gate: gate);
    await log.start();
    final services = build(usage: log);
    await show(tester, services, const GameScreen(mode: GameMode.practice, chosung: 'ㄱㅅ'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    const words = ['가수', '교수', '고삽', '긱슥'];
    for (final w in words) {
      await tester.enterText(find.byType(TextField), w);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));

    expect([for (final e in gate.sent) e.$1], ['game_start', 'game_end']);
    expect(gate.sent.last.$2, {
      'mode': 'practice',
      'score': 4,
      'common_words': 2,
      'rare_words': 1,
      'rejected_words': 1,
      'end_reason': 'timeUp',
      'revived': 0,
    });
    for (final w in words) {
      expect(gate.sent.toString(), isNot(contains(w)));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('설정 스위치로 끄고, 받을 곳이 없으면 스위치가 없다', (tester) async {
    final log = UsageLog(settings, gate: gate);
    await log.start();
    await show(tester, build(usage: log), const SettingsScreen());
    final row = find.widgetWithText(ListTile, '사용 기록 보내기');
    await tester.scrollUntilVisible(row, 100);
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(settings.usageLog, isFalse);
    expect(gate.collecting.last, isFalse);

    await tester.pumpWidget(const SizedBox());
    await show(tester, build(), const SettingsScreen());
    await tester.pumpAndSettle();
    expect(find.text('사용 기록 보내기', skipOffstage: false), findsNothing);
  });
}
