import 'dart:io';

import 'package:chosung_game/app_scope.dart';
import 'package:chosung_game/core/ads/ad_gate.dart';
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
import 'package:chosung_game/screens/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppServices services;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final records = Records(prefs);
    final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());
    services = AppServices(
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
    );
  });

  Future<String> openPractice(WidgetTester tester) async {
    final chosung = services.nextPracticeChosung();
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          home: GameScreen(mode: GameMode.practice, chosung: chosung),
        ),
      ),
    );
    return chosung;
  }

  testWidgets('카운트다운에서 나가면 다음에도 같은 초성이 나온다', (tester) async {
    final chosung = await openPractice(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    expect(services.nextPracticeChosung(), chosung);
  });

  testWidgets('오늘의 초성은 시작 전까지 홈과 카운트다운에서 보이지 않는다', (tester) async {
    await services.settings.markHowToSeen();
    final date = DailySchedule.gameDate();
    final chosung = services.schedule.chosungFor(date);
    final letters = {chosung, ...chosung.split('')};
    bool visible() => find
        .byWidgetPredicate(
          (w) =>
              (w is Text && letters.contains(w.data)) || (w is TextField && letters.contains(w.decoration?.hintText)),
        )
        .evaluate()
        .isNotEmpty;

    Future<void> home() async {
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    await home();
    expect(visible(), isFalse);

    await tester.tap(find.text('오늘의 초성 도전하기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 2; i++) {
      expect(visible(), isFalse, reason: '카운트다운에서 보고 나갈 수 있으면 안 된다');
      expect(services.records.hasPlayed(date), isFalse);
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(services.records.hasPlayed(date), isTrue);
    expect(visible(), isTrue);

    // 한 뒤에는 홈에서도 보인다
    await tester.pumpWidget(const SizedBox());
    await home();
    expect(visible(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('게임이 시작되면 다음에는 다른 초성이 나온다', (tester) async {
    final chosung = await openPractice(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(services.nextPracticeChosung(), isNot(chosung));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
