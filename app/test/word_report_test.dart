import 'dart:async';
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
import 'package:chosung_game/game/game_controller.dart';
import 'package:chosung_game/game/practice_deck.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:chosung_game/game/word_meanings.dart';
import 'package:chosung_game/game/word_reporter.dart';
import 'package:chosung_game/screens/contact_screen.dart';
import 'package:chosung_game/screens/game_screen.dart';
import 'package:chosung_game/screens/result_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeGate implements WordReportGate {
  FakeGate({this.enabled = true});

  @override
  bool enabled;

  WordReportResult result = WordReportResult.sent;
  final List<WordReport> sent = [];

  /// 있으면 이것이 끝날 때까지 답하지 않는다.
  Completer<void>? hold;

  @override
  Future<WordReportResult> send(WordReport report) async {
    sent.add(report);
    await hold?.future;
    return result;
  }
}

void main() {
  late SharedPreferences prefs;
  late FakeGate gate;

  WordReporter reporter() => WordReporter(prefs, gate: gate, appVersion: () async => '1.2.1+11');

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    gate = FakeGate();
  });

  group('제보 보내기', () {
    test('단어, 초성, 앱 버전을 보내고 대기 목록에서 지운다', () async {
      final r = reporter();
      await r.report('홍게');
      final sent = gate.sent.single;
      expect((sent.word, sent.chosung, sent.appVersion), ('홍게', 'ㅎㄱ', '1.2.1+11'));
      expect(sent.id, matches(RegExp(r'^홍게_[a-z0-9]{8}$')));
      expect(r.pendingCount, 0);
      expect(r.isReported('홍게'), isTrue);
    });

    test('같은 단어는 앱을 다시 켜도 한 번만 보낸다', () async {
      final r = reporter();
      await Future.wait([r.report('홍게'), r.report('홍게')]);
      await reporter().report('홍게');
      expect(gate.sent, hasLength(1));
    });

    test('2글자 한글이 아니면 보내지 않는다', () async {
      final r = reporter();
      for (final w in ['', '홍', '홍게살', 'ab', 'ㅎㄱ']) {
        await r.report(w);
      }
      expect(gate.sent, isEmpty);
    });

    test('연결이 안 되면 남겨 두었다가, 다음에 켰을 때 같은 이름으로 보낸다', () async {
      gate.result = WordReportResult.retryLater;
      await reporter().report('홍게');
      final next = reporter();
      expect(next.pendingCount, 1);
      expect(next.isReported('홍게'), isTrue);
      gate.result = WordReportResult.sent;
      await next.flush();
      expect(next.pendingCount, 0);
      expect(gate.sent.map((s) => s.id).toSet(), hasLength(1));
      expect(reporter().pendingCount, 0);
    });

    test('보내는 사이에 들어온 제보도 이어서 보낸다', () async {
      final r = reporter();
      gate.hold = Completer();
      final first = r.report('홍게');
      await pumpEventQueue();
      final second = r.report('찬란');
      await pumpEventQueue();
      expect(gate.sent, hasLength(1), reason: '한 번에 하나씩');
      gate.hold!.complete();
      await Future.wait([first, second]);
      expect(gate.sent.map((s) => s.word), ['홍게', '찬란']);
      expect(r.pendingCount, 0);
    });

    test('거절당한 제보가 다음 제보를 막지 않고, 켤 때마다 한 번씩 다섯 번까지만 다시 보낸다', () async {
      gate.result = WordReportResult.refused;
      final r = reporter();
      await r.report('홍게');
      await r.report('찬란');
      expect(gate.sent.map((s) => s.word), ['홍게', '찬란']);
      for (var i = 0; i < 10; i++) {
        await reporter().flush();
      }
      expect(gate.sent, hasLength(WordReporter.maxRefusals * 2));
      expect(reporter().pendingCount, 0);
    });

    test('저장된 값이 깨져 있어도 켜진다', () async {
      SharedPreferences.setMockInitialValues({
        'word_report_pending': ['{', '{"id":1}'],
      });
      prefs = await SharedPreferences.getInstance();
      expect(reporter().pendingCount, 0);
    });
  });

  group('화면', () {
    final dictionary = WordDictionary.parse(File('assets/data/dict.json').readAsStringSync());
    final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());

    Future<void> pump(WidgetTester tester, Widget home) async {
      final settings = AppSettings(prefs);
      final records = Records(prefs);
      const leaderboard = NoLeaderboardService();
      final services = AppServices(
        dictionary: dictionary,
        meanings: WordMeanings.fromMap(const {}),
        schedule: schedule,
        practiceDeck: PracticeDeck(prefs, schedule.list),
        records: records,
        settings: settings,
        fx: Fx(settings, loadSounds: false),
        ads: const NoAdGate(),
        review: ReviewPrompter(prefs),
        leaderboard: leaderboard,
        dailySubmitter: DailyScoreSubmitter(records: records, leaderboard: leaderboard),
        reminders: DailyReminders(prefs, records: records, gate: const NoNotificationGate()),
        updates: UpdatePrompter(prefs, gate: const NoUpdateGate()),
        wordReports: reporter(),
      );
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(home: home),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('결과 화면에서 한 번 누르면 그 단어만 보낸다', (tester) async {
      await pump(
        tester,
        const ResultScreen(
          mode: GameMode.practice,
          chosung: 'ㄱㅅ',
          words: [],
          score: 0,
          rejected: ['갬숙', '갬속'],
          endReason: EndReason.timeUp,
          justFinished: false,
        ),
      );
      expect(find.text('제보하기'), findsNWidgets(2));
      await tester.tap(find.text('제보하기').first);
      await tester.pump();
      expect(find.text('제보했어요'), findsOneWidget);
      expect(find.text('제보하기'), findsOneWidget);
      await tester.tap(find.text('제보했어요'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(gate.sent.map((s) => s.word), ['갬숙']);
    });

    testWidgets('문의하기에서 직접 입력해 제보하고, 이어서 또 할 수 있다', (tester) async {
      await pump(tester, const ContactScreen());
      expect(find.text('메일로 문의하기'), findsOneWidget);
      Future<void> enter(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.text('단어 제보하기'));
        await tester.pump();
      }

      await enter('');
      expect(find.text('제보할 단어를 입력해 주세요'), findsOneWidget);
      await enter('갬숙이');
      expect(find.text('2글자 한글 단어만 제보할 수 있어요'), findsOneWidget);
      expect(find.text('갬숙이'), findsOneWidget, reason: '고칠 수 있게 지우지 않는다');
      await enter('감사');
      expect(find.textContaining('이미 정답으로'), findsOneWidget);
      await enter(' 갬 숙 ');
      expect(find.textContaining('제보했어요. 고마워요'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      await enter('갬숙');
      expect(find.textContaining('이미 제보했어요'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(gate.sent.map((s) => s.word), ['갬숙']);
    });

    testWidgets('작은 화면에 키보드가 올라와도 버튼이 보이고 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, const ContactScreen());
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pump();
      expect(tester.getBottomLeft(find.byType(FilledButton)).dy, lessThanOrEqualTo(308));
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      final message = tester.getRect(find.text('제보할 단어를 입력해 주세요'));
      expect(message.top, greaterThan(kToolbarHeight));
      expect(message.bottom, lessThanOrEqualTo(308));
      expect(tester.takeException(), isNull);
    });

    testWidgets('받을 곳이 없으면 메일 문의만 나온다', (tester) async {
      gate.enabled = false;
      await pump(tester, const ContactScreen());
      expect(find.text('단어 제보'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('메일로 문의하기'), findsOneWidget);
    });
  });
}
