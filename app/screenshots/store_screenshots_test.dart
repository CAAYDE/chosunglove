// 스토어용 앱 화면 캡처. 실제 위젯을 그대로 그려 PNG로 저장한다 (키보드, 에뮬레이터 불필요).
//
// 실행 (app 폴더에서):
//   flutter test screenshots/store_screenshots_test.dart --update-goldens
// 결과: screenshots/out/*.png (1080x2340, 폰 화면 그대로)
//
// 일반 테스트(test/)와 분리해 두었다. 화면을 고친 뒤 다시 실행하면 새로 뽑힌다.
import 'dart:io';

import 'package:chosung_game/app_scope.dart';
import 'package:chosung_game/config.dart';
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
import 'package:chosung_game/game/practice_deck.dart';
import 'package:chosung_game/game/records.dart';
import 'package:chosung_game/game/word_dictionary.dart';
import 'package:chosung_game/game/word_meanings.dart';
import 'package:chosung_game/game/word_reporter.dart';
import 'package:chosung_game/screens/game_screen.dart';
import 'package:chosung_game/screens/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _size = Size(1080, 2340); // 갤럭시 M20 화면 비율
const _dpr = 2.625;

/// 결과 화면용. 단어 칩 5개가 한 줄에 딱 맞는 폭(약 368dp)이라 오른쪽이 비어 보이지 않는다.
const _resultDpr = 2.935;

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(File(p).readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
}

Future<AppServices> _services({Map<String, Object> prefs = const {}}) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final settings = AppSettings(p);
  final records = Records(p);
  final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());
  return AppServices(
    dictionary: WordDictionary.parse(File('assets/data/dict.json').readAsStringSync()),
    meanings: WordMeanings(),
    schedule: schedule,
    practiceDeck: PracticeDeck(p, schedule.list),
    records: records,
    settings: settings,
    fx: Fx(settings, loadSounds: false),
    ads: const NoAdGate(),
    review: ReviewPrompter(p),
    leaderboard: const _ShownLeaderboard(),
    dailySubmitter: DailyScoreSubmitter(records: records, leaderboard: const NoLeaderboardService()),
    reminders: DailyReminders(p, records: records, gate: const NoNotificationGate()),
    updates: UpdatePrompter(p, gate: const NoUpdateGate()),
    wordReports: WordReporter(p, gate: const NoWordReportGate(), appVersion: () async => ''),
  );
}

/// 실제 앱처럼 랭킹 버튼이 켜진 화면을 찍기 위한 것. 로그인은 안 된 상태.
class _ShownLeaderboard extends NoLeaderboardService {
  const _ShownLeaderboard();

  @override
  bool get enabled => true;
}

/// 어제까지 닷새 연속으로 참여한 기록. 잔디와 연속 카드가 비어 보이지 않게.
Map<String, Object> _played() {
  final today = DailySchedule.gameDate();
  String key(int ago) => DailySchedule.dateKey(today.subtract(Duration(days: ago)));
  return {
    for (final (i, score) in [9, 4, 13, 7, 15].indexed) 'daily_${key(i + 1)}': '{"c":"ㄱㅅ","w":[],"s":$score}',
    'daily_last': key(1),
    'daily_streak': 5,
    'daily_best_streak': 5,
  };
}

Widget _app(AppServices s, Widget home) => AppScope(
  services: s,
  child: MaterialApp(debugShowCheckedModeBanner: false, theme: AppTheme.light(), home: home),
);

Future<void> _shot(WidgetTester tester, String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));

void main() {
  setUpAll(() async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
    await _loadFont('Pretendard', [
      for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Pretendard-$w.otf',
    ]);
    await _loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
  });

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = _size
      ..devicePixelRatio = _dpr;
  });

  testWidgets('홈과 첫 실행 안내', (tester) async {
    final s = await _services(prefs: _played());
    await tester.pumpWidget(_app(s, const HomeScreen()));
    await tester.pump(); // 첫 실행 여부를 저장한 뒤 안내 팝업이 열린다
    await tester.pump(const Duration(milliseconds: 900)); // 안내 팝업 등장 애니메이션
    await _shot(tester, 's0_howto');

    await tester.tap(find.text('시작하기'));
    await tester.pump(); // 팝업이 닫히기 시작
    await tester.pump(const Duration(milliseconds: 900));
    await _shot(tester, 's1_home');
  });

  testWidgets('카운트다운, 게임 중, 결과', (tester) async {
    final s = await _services(prefs: {'onboarding_how_to_seen': true, ..._played()});
    final date = DailySchedule.gameDate();
    const chosung = 'ㅈㅅ'; // 찍는 날짜와 상관없이 스토어 이미지끼리 같은 초성이 나오게

    // 흔한 단어 9개 + 희귀 단어 2개. 사전 전체에서 고르게 뽑아 실제 플레이처럼 보이게 한다
    final common = s.dictionary.commonFor(chosung).toList()..sort();
    List<String> spread(List<String> list, int n) => [
      for (var i = 0; i < n; i++) list[(i * list.length) ~/ n + list.length ~/ (2 * n)],
    ];
    final all = File('assets/data/dict.json').readAsStringSync();
    final m = RegExp(
      '"$chosung":'
      r'\[([^\]]*)\]',
    ).firstMatch(all)!;
    final rareAll = m
        .group(1)!
        .split(',')
        .map((e) => e.replaceAll('"', ''))
        .where((w) => !s.dictionary.isCommon(chosung, w))
        .toList();
    // 희귀 단어는 흔한 단어에 자주 나오는 글자로만 된 것을 골라 그럴듯하게
    final syll = <String, int>{};
    for (final w in common) {
      for (final ch in w.split('')) {
        syll[ch] = (syll[ch] ?? 0) + 1;
      }
    }
    int score(String w) => w.split('').map((c) => syll[c] ?? 0).reduce((a, b) => a < b ? a : b);
    rareAll.sort((a, b) => score(b).compareTo(score(a)));
    final words = spread(common, 9)..insertAll(3, rareAll.take(2));
    words.insert(7, words.removeAt(4)); // 희귀 단어가 붙어 있지 않게

    await tester.pumpWidget(
      _app(
        s,
        GameScreen(mode: GameMode.daily, chosung: chosung, gameDate: date, puzzleNumber: s.schedule.puzzleNumber(date)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, 's2_countdown');

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 500));
    for (final w in words) {
      await tester.enterText(find.byType(TextField), w);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump(const Duration(milliseconds: 2500)); // 사람이 치는 속도 정도
    }
    await tester.pump(const Duration(milliseconds: 600));
    await _shot(tester, 's3_game');

    tester.view.devicePixelRatio = _resultDpr;

    // 시간 종료까지 진행 → 결과 화면
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(const Duration(seconds: 2));
    await _shot(tester, 's4_result');

    // 놓친 단어는 연속 기록 카드 아래에 있어 끝까지 내린 뒤 찍는다
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('광고 보고 더 보기'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pump(const Duration(seconds: 1));
    await _shot(tester, 's5_missed');
    expect(AppConfig.unlockedMissedWords, greaterThan(AppConfig.freeMissedWords));

    await tester.tap(find.text('결과 공유하기'));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // 시트가 올라오고 타일이 튀어나오는 애니메이션
    }
    await _shot(tester, 's6_share');
  });
}
