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
import 'package:chosung_game/game/practice_deck.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:chosung_game/game/word_meanings.dart';
import 'package:chosung_game/game/word_reporter.dart';
import 'package:chosung_game/screens/game_screen.dart';
import 'package:chosung_game/screens/home_screen.dart';
import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeUpdateGate implements UpdateGate {
  UpdateCheck result = const UpdateCheck(UpdateStatus.none);
  Completer<void>? checkBlocker;
  Completer<DownloadResult> downloading = Completer();
  int checks = 0;
  int downloads = 0;
  int installs = 0;

  @override
  Future<UpdateCheck> check() async {
    checks++;
    await checkBlocker?.future;
    return result;
  }

  @override
  Future<DownloadResult> download() {
    downloads++;
    return (downloading = Completer()).future;
  }

  @override
  void install() => installs++;
}

void main() {
  late SharedPreferences prefs;
  late FakeUpdateGate gate;
  late UpdatePrompter prompter;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    gate = FakeUpdateGate();
    prompter = UpdatePrompter(prefs, gate: gate);
  });

  group('안내 간격', () {
    final start = DateTime(2026, 12, 24, 16);
    Future<void> runAt(DateTime at, {UpdatePrompter? by}) => withClock(
      Clock.fixed(at),
      () => (by ?? prompter).run(canShow: () => true, onStoreSheet: () {}, askRestart: () async => false),
    );

    test('같은 버전은 3일 동안 다시 묻지 않고, 앱을 다시 켜도 기억한다', () async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await runAt(start);
      expect(gate.downloads, 1);
      await runAt(start.add(const Duration(days: 2)), by: UpdatePrompter(prefs, gate: gate));
      expect(gate.downloads, 1);
      await runAt(start.add(const Duration(days: 3)));
      expect(gate.downloads, 2);
    });

    test('더 새로운 버전이 나오면 바로 묻는다', () async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await runAt(start);
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 11);
      await runAt(start.add(const Duration(hours: 1)));
      expect(gate.downloads, 2);
    });

    test('동의했는데 받지 못했으면 3일이 아니라 하루 뒤에 다시 묻는다', () async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await runAt(start);
      await withClock(Clock.fixed(start), () async {
        gate.downloading.complete(DownloadResult.failed);
        await Future<void>.delayed(Duration.zero);
      });
      await runAt(start.add(const Duration(hours: 23)));
      expect(gate.downloads, 1);
      await runAt(start.add(const Duration(days: 1)));
      expect(gate.downloads, 2);
    });

    test('안내할 것이 없으면 30분 동안은 스토어에 다시 물어보지 않는다', () async {
      await runAt(start);
      await runAt(start.add(const Duration(minutes: 29)));
      expect(gate.checks, 1);
      await runAt(start.add(const Duration(minutes: 30)));
      expect(gate.checks, 2);
    });

    test('기기 시계를 뒤로 돌려도 영영 막히지 않는다', () async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await runAt(start);
      await runAt(start.subtract(const Duration(days: 30)));
      expect(gate.downloads, 2);
    });

    test('새 버전이 없으면 아무것도 띄우지 않는다', () async {
      await runAt(start);
      expect(gate.downloads, 0);
    });
  });

  test('확인하는 사이 게임을 시작했으면 띄우지 않고, 물은 것으로 치지도 않는다', () async {
    gate
      ..result = const UpdateCheck(UpdateStatus.available, versionCode: 10)
      ..checkBlocker = Completer();
    var home = true;
    final run = prompter.run(canShow: () => home, onStoreSheet: () {}, askRestart: () async => false);
    home = false;
    gate.checkBlocker!.complete();
    await run;
    expect(gate.downloads, 0);

    home = true;
    await prompter.run(canShow: () => home, onStoreSheet: () {}, askRestart: () async => false);
    expect(gate.downloads, 1);
  });

  test('받는 중에 앱을 다시 켜도, 다 받은 뒤 홈에 오면 바로 묻는다', () async {
    var asked = 0;
    Future<void> run() => prompter.run(
      canShow: () => true,
      onStoreSheet: () {},
      askRestart: () async {
        asked++;
        return false;
      },
    );
    gate.result = const UpdateCheck(UpdateStatus.downloading, versionCode: 10);
    await run();
    gate.result = const UpdateCheck(UpdateStatus.downloaded, versionCode: 10);
    await run();
    expect(asked, 1);
  });

  test('겹쳐 불러도 창은 한 번만 뜬다', () async {
    gate
      ..result = const UpdateCheck(UpdateStatus.available, versionCode: 10)
      ..checkBlocker = Completer();
    final first = prompter.run(canShow: () => true, onStoreSheet: () {}, askRestart: () async => false);
    await prompter.run(canShow: () => true, onStoreSheet: () {}, askRestart: () async => false);
    gate.checkBlocker!.complete();
    await first;
    expect((gate.checks, gate.downloads), (1, 1));
  });

  test('다시 시작을 고르면 설치하고, 나중에를 고르면 앱을 다시 켜도 하루 동안 묻지 않는다', () async {
    gate.result = const UpdateCheck(UpdateStatus.downloaded, versionCode: 10);
    final start = DateTime(2026, 12, 24, 16);
    var asked = 0;
    // 앱을 새로 켠 것처럼 매번 새로 만든다
    Future<void> runAt(DateTime at, {required bool answer}) => withClock(
      Clock.fixed(at),
      () => UpdatePrompter(prefs, gate: gate).run(
        canShow: () => true,
        onStoreSheet: () {},
        askRestart: () async {
          asked++;
          return answer;
        },
      ),
    );
    await runAt(start, answer: false);
    await runAt(start.add(const Duration(hours: 23)), answer: true);
    expect((asked, gate.installs), (1, 0));
    await runAt(start.add(const Duration(days: 1)), answer: true);
    expect((asked, gate.installs), (2, 1));
  });

  group('플레이 연결', () {
    const channel = MethodChannel('de.ffuf.in_app_update/methods');
    final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<UpdateStatus> statusFor({required int availability, required int install, bool allowed = true}) async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {
          'updateAvailability': availability,
          'immediateAllowed': true,
          'immediateAllowedPreconditions': <int>[],
          'flexibleAllowed': allowed,
          'flexibleAllowedPreconditions': <int>[],
          'availableVersionCode': 10,
          'installStatus': install,
          'packageName': 'test',
          'clientVersionStalenessDays': null,
          'updatePriority': 0,
        },
      );
      return (await const PlayUpdateGate().check()).status;
    }

    test('플레이의 상태를 안내 상태로 옮긴다', () async {
      expect(await statusFor(availability: 1, install: 0), UpdateStatus.none);
      expect(await statusFor(availability: 2, install: 0), UpdateStatus.available);
      expect(await statusFor(availability: 2, install: 0, allowed: false), UpdateStatus.none);
      expect(await statusFor(availability: 2, install: 2), UpdateStatus.downloading);
      expect(await statusFor(availability: 2, install: 6), UpdateStatus.available, reason: '받다가 취소');
      expect(await statusFor(availability: 3, install: 11), UpdateStatus.downloaded);
    });

    test('플레이 스토어에서 설치하지 않은 앱처럼 오류가 나도 조용히 넘어간다', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'TASK_FAILURE'));
      expect((await const PlayUpdateGate().check()).status, UpdateStatus.none);
      expect(await const PlayUpdateGate().download(), DownloadResult.failed);
      messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'USER_DENIED_UPDATE'));
      expect(await const PlayUpdateGate().download(), DownloadResult.declined);
      const PlayUpdateGate().install();
      await Future<void>.delayed(Duration.zero);
    });
  });

  group('홈 화면', () {
    Future<void> openHome(WidgetTester tester, {bool howToSeen = true}) async {
      final settings = AppSettings(prefs);
      if (howToSeen) await settings.markHowToSeen();
      final records = Records(prefs);
      final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());
      final services = AppServices(
        dictionary: WordDictionary.parse(File('assets/data/dict.json').readAsStringSync()),
        meanings: WordMeanings(),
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
        updates: prompter,
        wordReports: WordReporter(prefs, gate: const NoWordReportGate(), appVersion: () async => ''),
      );
      await tester.pumpWidget(
        AppScope(
          services: services,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('다 받으면 홈에서 다시 시작할지 묻고 설치한다', (tester) async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await openHome(tester);
      expect(gate.downloads, 1);
      expect(find.text('새 버전을 받았어요'), findsNothing);

      gate.result = const UpdateCheck(UpdateStatus.downloaded, versionCode: 10);
      gate.downloading.complete(DownloadResult.done);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('새 버전을 받았어요'), findsOneWidget);
      await tester.tap(find.text('다시 시작'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(gate.installs, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('게임 중에 다 받으면 홈으로 돌아온 뒤에 묻는다', (tester) async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await openHome(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.text('연습 모드'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      gate.result = const UpdateCheck(UpdateStatus.downloaded, versionCode: 10);
      gate.downloading.complete(DownloadResult.done);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('새 버전을 받았어요'), findsNothing);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('새 버전을 받았어요'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('게임을 끝까지 하고 결과 화면을 거쳐 홈에 와도 묻는다', (tester) async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await openHome(tester);
      await tester.pump(const Duration(seconds: 4)); // 업데이트 창을 기다리는 입력 막기가 풀릴 때까지
      await tester.tap(find.text('연습 모드'));
      await tester.pump();
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('연습 결과'), findsOneWidget);

      gate.result = const UpdateCheck(UpdateStatus.downloaded, versionCode: 10);
      gate.downloading.complete(DownloadResult.done);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('새 버전을 받았어요'), findsNothing);

      Navigator.of(tester.element(find.text('연습 결과'))).pop();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('새 버전을 받았어요'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('업데이트 창이 뜨기 직전에는 오늘의 초성을 눌러도 시작되지 않고, 창이 닫히면 풀린다', (tester) async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await openHome(tester);
      expect(gate.downloads, 1);
      // 앱이 뒤로 가는 신호가 창이 보이기 전에 와도 풀리지 않는다
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      await tester.tap(find.text('오늘의 초성 도전하기'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(GameScreen), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(find.text('오늘의 초성 도전하기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(GameScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('업데이트 창이 뜨기 전에 이미 누르고 있던 버튼도 게임을 시작하지 않는다', (tester) async {
      gate
        ..result = const UpdateCheck(UpdateStatus.available, versionCode: 10)
        ..checkBlocker = Completer();
      await openHome(tester);
      final finger = await tester.startGesture(tester.getCenter(find.text('오늘의 초성 도전하기')));
      await tester.pump(const Duration(milliseconds: 200));
      gate.checkBlocker!.complete();
      await tester.pump();
      await tester.pump();
      expect(gate.downloads, 1);
      await finger.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(GameScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('첫 실행의 게임 방법 창이 떠 있는 동안에는 확인하지 않는다', (tester) async {
      gate.result = const UpdateCheck(UpdateStatus.available, versionCode: 10);
      await openHome(tester, howToSeen: false);
      expect(gate.checks, 0);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
