import 'dart:io';

import 'package:chosung_game/app_scope.dart';
import 'package:chosung_game/core/ads/ad_gate.dart';
import 'package:chosung_game/core/feedback/feedback.dart';
import 'package:chosung_game/core/leaderboard/leaderboard_service.dart';
import 'package:chosung_game/core/notifications/notification_gate.dart';
import 'package:chosung_game/core/review/review_prompter.dart';
import 'package:chosung_game/core/settings/app_settings.dart';
import 'package:chosung_game/game/daily_reminders.dart';
import 'package:chosung_game/game/daily_schedule.dart';
import 'package:chosung_game/game/daily_score_submitter.dart';
import 'package:chosung_game/game/practice_deck.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:chosung_game/screens/game_screen.dart';
import 'package:flutter/material.dart';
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
