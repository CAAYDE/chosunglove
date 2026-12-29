import 'dart:io';

import 'package:chosung_game/app_scope.dart';
import 'package:chosung_game/core/ads/ad_gate.dart';
import 'package:chosung_game/core/feedback/feedback.dart';
import 'package:chosung_game/core/leaderboard/leaderboard_service.dart';
import 'package:chosung_game/core/notifications/notification_gate.dart';
import 'package:chosung_game/core/report/word_report_gate.dart';
import 'package:chosung_game/core/review/review_prompter.dart';
import 'package:chosung_game/core/settings/app_settings.dart';
import 'package:chosung_game/core/theme/app_theme.dart';
import 'package:chosung_game/core/update/update_gate.dart';
import 'package:chosung_game/core/update/update_prompter.dart';
import 'package:chosung_game/game/daily_reminders.dart';
import 'package:chosung_game/game/daily_schedule.dart';
import 'package:chosung_game/game/daily_score_submitter.dart';
import 'package:chosung_game/game/game_controller.dart';
import 'package:chosung_game/game/practice_deck.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:chosung_game/game/word_meanings.dart';
import 'package:chosung_game/game/word_reporter.dart';
import 'package:chosung_game/screens/game_screen.dart';
import 'package:chosung_game/screens/home_screen.dart';
import 'package:chosung_game/screens/result_screen.dart';
import 'package:chosung_game/widgets/streak_card.dart';
import 'package:chosung_game/widgets/streak_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 로그인 전인 랭킹. 로그인 창이 언제 뜨는지 센다.
class SignedOutRanking extends NoLeaderboardService {
  int signIns = 0;

  @override
  bool get enabled => true;

  @override
  Future<bool> signIn() async {
    signIns++;
    return false;
  }
}

void main() {
  final today = DailySchedule.gameDate();
  DateTime ago(int days) => today.subtract(Duration(days: days));

  Future<Records> load([Map<String, Object> saved = const {}]) async {
    SharedPreferences.setMockInitialValues(saved);
    return Records(await SharedPreferences.getInstance());
  }

  /// [daysAgo]에 참여하고 [score]점을 남긴다.
  Future<void> play(Records r, int daysAgo, {int score = 3}) async {
    await r.startDaily(ago(daysAgo), 'ㄱㅅ');
    await r.saveDaily(ago(daysAgo), DailyRecord(chosung: 'ㄱㅅ', words: const ['감사'], score: score));
  }

  group('잔디 기록', () {
    test('참여, 쉰 날, 보호권, 아직 안 한 오늘을 구분한다', () async {
      final r = await load();
      for (final d in [6, 5, 3]) {
        await play(r, d);
      }
      // 4일 전은 처음에 받은 보호권으로 넘겼고, 2일 전부터는 쉬어서 끊겼다
      expect(r.recentDays(today, 7).map((d) => d.kind), [
        StreakDayKind.played,
        StreakDayKind.played,
        StreakDayKind.shield,
        StreakDayKind.played,
        StreakDayKind.missed,
        StreakDayKind.missed,
        StreakDayKind.pending,
      ]);
    });

    test('오늘 하기 전에도, 지금 보호권으로 버티는 날은 방패로 보인다', () async {
      final r = await load();
      await play(r, 2);
      expect(r.recentDays(today, 3)[1].kind, StreakDayKind.shield);
      await play(r, 0);
      expect(r.recentDays(today, 3)[1].kind, StreakDayKind.shield);
    });

    test('1.1에서 마지막으로 쓴 보호권도, 1.2에서 또 쓴 뒤까지 남는다', () async {
      final r = await load({
        'daily_last': DailySchedule.dateKey(ago(4)),
        'daily_streak': 5,
        'streak_shields': 1,
        'streak_event': '${DailySchedule.dateKey(ago(4))}|5|1|0',
      });
      expect(r.recentDays(today, 6).first.kind, StreakDayKind.shield);
      await play(r, 2);
      final kinds = r.recentDays(today, 6).map((d) => d.kind).toList();
      expect([kinds[0], kinds[2]], [StreakDayKind.shield, StreakDayKind.shield]);
    });

    test('점수에 따라 네 단계, 참여하지 않은 날은 단계가 없다', () {
      int? level(int score) => StreakDay(today, StreakDayKind.played, score: score).level;
      expect([0, 1, 5, 6, 11, 12, 40].map(level), [0, 1, 1, 2, 2, 3, 3]);
      expect(StreakDay(today, StreakDayKind.missed).level, isNull);
    });

    test('8주가 넘은 기록도 남고, 400일이 지나면 보호권 날짜까지 지운다', () async {
      final r = await load({
        'daily_${DailySchedule.dateKey(ago(100))}': '{"c":"ㄱㅅ","w":[]}',
        'daily_${DailySchedule.dateKey(ago(401))}': '{"c":"ㄱㅅ","w":[]}',
        'streak_shield_days': [DailySchedule.dateKey(ago(401)), DailySchedule.dateKey(ago(3))],
      });
      await r.pruneOldDaily(today);
      expect(r.hasPlayed(ago(100)), isTrue);
      expect(r.hasPlayed(ago(401)), isFalse);
      expect(r.recentDays(today, 402).first.kind, StreakDayKind.missed);
      expect(r.recentDays(today, 4).first.kind, StreakDayKind.shield);
    });

    test('화면 전체로 축하하는 날', () {
      final days = [for (var i = 0; i <= 100; i++) i].where(Records.isMilestone);
      expect(days, [7, 14, 21, 28, 30, 35, 42, 49, 56, 63, 70, 77, 84, 91, 98, 100]);
    });
  });

  group('화면', () {
    // 실제 글꼴로 재야 넘침을 제대로 본다
    setUpAll(() async {
      final loader = FontLoader('Pretendard');
      for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
        loader.addFont(File('assets/fonts/Pretendard-$weight.otf').readAsBytes().then(ByteData.sublistView));
      }
      await loader.load();
    });

    late AppServices services;
    late SignedOutRanking ranking;

    Future<void> pump(
      WidgetTester tester,
      int streak, {
      Widget? screen,
      bool finished = true,
      bool still = false,
      Size size = const Size(360, 780),
      double textScale = 1,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final records = await load();
      for (var d = streak - 1; d >= 0; d--) {
        await play(records, d, score: 14);
      }
      final prefs = await SharedPreferences.getInstance();
      final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());
      final settings = AppSettings(prefs);
      await settings.markHowToSeen();
      ranking = SignedOutRanking();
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
        leaderboard: ranking,
        dailySubmitter: DailyScoreSubmitter(records: records, leaderboard: ranking),
        reminders: DailyReminders(prefs, records: records, gate: const NoNotificationGate()),
        updates: UpdatePrompter(prefs, gate: const NoUpdateGate()),
        wordReports: WordReporter(prefs, gate: const NoWordReportGate(), appVersion: () async => ''),
      );
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still, textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home:
                screen ??
                ResultScreen(
                  mode: GameMode.daily,
                  chosung: 'ㄱㅅ',
                  words: const ['감사'],
                  score: 14,
                  endReason: EndReason.timeUp,
                  gameDate: today,
                  puzzleNumber: 1,
                  justFinished: finished,
                ),
          ),
        ),
      );
    }

    testWidgets('평소에는 카드만 움직이고, 화면을 덮지 않는다', (tester) async {
      await pump(tester, 4);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(StreakCard), findsOneWidget);
      expect(find.text('내일도 오면 5일이에요'), findsOneWidget);
      expect(find.text('계속하기'), findsNothing);
      expect(ranking.signIns, 1);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    testWidgets('7일이면 화면을 덮고, 로그인 창은 닫은 뒤에 뜬다', (tester) async {
      await pump(tester, 7);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pumpAndSettle();
      expect(find.text('계속하기'), findsOneWidget);
      expect(find.text('7일 연속 참여로 보호권 1개를 받았어요'), findsOneWidget);
      expect(ranking.signIns, 0, reason: '축하 위로 로그인 창이 덮이면 안 된다');
      await tester.tap(find.text('자랑하기'));
      await tester.pumpAndSettle();
      expect(find.text('연속 기록 자랑하기'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.text('계속하기'));
      await tester.pumpAndSettle();
      expect(find.text('계속하기'), findsNothing);
      expect(ranking.signIns, 1);
      expect(find.text('7일 기록 자랑하기'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    testWidgets('연출 중에 누르면 바로 마지막 모습이 된다', (tester) async {
      await pump(tester, 30);
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<ChosungBuddies>(find.byType(ChosungBuddies)).happy, isFalse);
      await tester.tapAt(const Offset(180, 300));
      await tester.pump();
      expect(tester.widget<ChosungBuddies>(find.byType(ChosungBuddies)).happy, isTrue);
      expect(find.text('30일을 채웠어요. 정말 대단해요'), findsOneWidget);
      await tester.tap(find.text('계속하기'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    testWidgets('결과를 다시 볼 때는 연출 없이 카드만 보인다', (tester) async {
      await pump(tester, 7, finished: false);
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('계속하기'), findsNothing);
      expect(find.byType(StreakCard), findsOneWidget);
    });

    testWidgets('연출이 뜨기 전에 결과 화면을 나가면 뜨지 않는다', (tester) async {
      await pump(tester, 7);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });

    for (final (size, scale) in [(const Size(320, 568), 1.0), (const Size(360, 640), 2.0)]) {
      testWidgets('작은 화면 $size, 글자 $scale배에서도 넘치지 않고, 움직임을 끈 기기에서는 바로 보인다', (tester) async {
        await pump(tester, 100, still: true, size: size, textScale: scale);
        await tester.pump(const Duration(milliseconds: 900));
        await tester.pump();
        await tester.pump();
        expect(tester.widget<ChosungBuddies>(find.byType(ChosungBuddies)).happy, isTrue);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('계속하기'));
        await tester.pumpAndSettle(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('홈에서 연속 참여를 누르면 잔디가 열리고, 칸을 누르면 그날 기록이 나온다', (tester) async {
      await pump(tester, 3, screen: const HomeScreen());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('연속 참여'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('최근 8주 동안 3일 참여했어요'), findsOneWidget);
      expect(find.text('ㄱㅅ 14점'), findsOneWidget);
      final old = ago(20);
      await tester.tap(find.bySemanticsLabel(RegExp('^${old.month}월 ${old.day}일 ')));
      await tester.pump();
      expect(find.text('쉬어 간 날이에요'), findsOneWidget);
      await tester.tap(find.text('닫기'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('닫기'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('작은 화면과 큰 글씨에서도 잔디 창이 넘치지 않는다', (tester) async {
      await pump(tester, 3, screen: const HomeScreen(), size: const Size(320, 568), textScale: 1.6);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.scrollUntilVisible(find.text('연속 참여'), 80, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('연속 참여'));
      await tester.pump();
      await tester.tap(find.text('연속 참여'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('닫기'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
