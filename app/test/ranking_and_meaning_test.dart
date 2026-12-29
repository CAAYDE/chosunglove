import 'dart:convert';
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
import 'package:chosung_game/screens/game_screen.dart';
import 'package:chosung_game/screens/ranking_flow.dart';
import 'package:chosung_game/screens/ranking_screen.dart';
import 'package:chosung_game/screens/result_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:games_services/games_services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeRanking extends NoLeaderboardService {
  DailyRanking? ranking;
  int loads = 0;

  @override
  bool get enabled => true;

  @override
  Future<bool> isSignedIn() async => true;

  @override
  Future<DailyRanking?> loadDailyRanking() async {
    loads++;
    return ranking;
  }
}

LeaderboardScoreData score(int rank, int value, String name, String? id) => LeaderboardScoreData(
  rank: rank,
  displayScore: '$value',
  rawScore: value,
  timestampMillis: 0,
  scoreHolder: PlayerData(playerID: id, displayName: name),
);

void main() {
  late AppServices services;
  late FakeRanking leaderboard;
  final dictionary = WordDictionary.parse(File('assets/data/dict.json').readAsStringSync());
  final schedule = DailySchedule.parse(File('assets/data/schedule.json').readAsStringSync());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = AppSettings(prefs);
    final records = Records(prefs);
    leaderboard = FakeRanking();
    services = AppServices(
      dictionary: dictionary,
      meanings: WordMeanings.fromMap(const {
        '감사': ['k', '고맙게 여김.', '자세히 살펴봄.'],
      }),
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
      wordReports: WordReporter(prefs, gate: const NoWordReportGate(), appVersion: () async => ''),
    );
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(home: home),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('뜻 자료', () {
    test('일정표의 모든 초성에 뜻 파일이 있고, 흔한 단어에는 모두 뜻이 있다', () {
      // 사전에 없어서 직접 넣은 단어는 뜻이 없다 (시트가 우리말샘 링크로 안내)
      final handAdded = File('../tools/extra_words.txt')
          .readAsLinesSync()
          .map((l) => l.split('#').first.trim())
          .where((l) => l.isNotEmpty)
          .toSet();
      for (final c in schedule.list) {
        final meanings = WordMeanings.parse(File(WordMeanings.assetFor(c)).readAsStringSync());
        expect(
          dictionary.commonFor(c).where((w) => !meanings.containsKey(w) && !handAdded.contains(w)),
          isEmpty,
          reason: c,
        );
        for (final MapEntry(:key, :value) in meanings.entries) {
          expect(dictionary.isValid(c, key), isTrue, reason: key);
          expect(value.length, greaterThan(1), reason: key);
          expect(value.any((m) => m.trim().isEmpty), isFalse, reason: key);
          expect(WordMeaning.fromRow(value).source, isNotEmpty);
        }
      }
    });

    test('뜻풀이에 사전 내부 표시나 빈칸이 남지 않는다', () {
      final broken = {
        '빈 따옴표': RegExp(r'‘\s*’|“\s*”'),
        '참조 번호': RegExp(r'[가-힣]0\d(?!\d)|‘[^’]*[가-힣] ?\d+’|「\d+」|\[\d'),
        '태그': RegExp(r'</?[A-Za-z]|_no>|<img'),
        '화살표나 밑줄': RegExp(r'[→⇒_]'),
        '숫자가 빠진 차례': RegExp(r'(?<![가-힣])제(대|호|회|위|족)(,| (왕|태풍|대통령|원소)|에서)'),
        '폰트에 없는 글자': RegExp(r'[\uE000-\uF8FF]'),
      };
      final found = <String>[];
      for (final file in Directory('assets/data/meanings').listSync().whereType<File>()) {
        for (final MapEntry(:key, :value) in WordMeanings.parse(file.readAsStringSync()).entries) {
          for (final text in value.skip(1)) {
            for (final MapEntry(key: kind, value: pattern) in broken.entries) {
              if (pattern.hasMatch(text)) found.add('$key ($kind): $text');
            }
          }
        }
      }
      expect(found, isEmpty);
    });

    test('본문의 숫자는 남기고, 널리 쓰는 뜻이 나온다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final m = WordMeanings();
      Future<String> first(String chosung, String word) async => (await m.of(chosung, word))!.senses.first;
      expect(await first('ㅇㅇ', '우왕'), contains('제32대 왕'));
      expect(await first('ㅍㅋ', '피코'), contains('10⁻¹²배'));
      expect((await m.of('ㅎㄱ', '황기'))!.senses, contains(startsWith('‘황기’의 뿌리')));
      expect(await first('ㅇㄷ', '위대'), contains('훌륭하다'));
      expect(await first('ㅇㄱ', '애기'), startsWith('‘아기’ 참고. '));
    });

    test('드문 뜻이 흔한 뜻을 밀어내지 않는다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final m = WordMeanings();
      const expected = {
        ('ㄷㅅ', '다시'): '반복해서 또', // 부사
        ('ㄹㅋ', '루키'): '새로 데뷔한 운동선수', // 영화 제목보다 먼저
        ('ㅈㅂ', '좀비'): '되살아난 시체', // meaning_order.txt
        ('ㄱㅅ', '갓생'): '모범적인 삶',
        ('ㄴㅆ', '남씨'): '성(姓)의 하나', // 표준국어대사전에는 위도 뜻만 있다
        ('ㅇㅇ', '유약'): '도자기',
        ('ㄹㄹ', '룰렛'): '구멍 뚫린 원반', // "도박 기구의 하나."에서 끊기지 않게
        ('ㄱㄴ', '급냉'): '급속히 얼리거나', // 표준어 "급랭"의 뜻
        ('ㅎㄱ', '허그'): '사람을 품에 안거나', // "포옹"의 뜻. 자료에는 공기업 이름만 있다
        ('ㅂㅌ', '방탈'): '‘방 탈출’ 참고.',
        ('ㄸㄸ', '딱딱'): '매우 굳고 단단하다', // 부사와 어근이 모두 있다
        ('ㄲㄲ', '깔깔'): '웃는 소리',
        ('ㅊㅇ', '창원'): '공업 도시', // "창원하다"의 어근보다 지명
        ('ㅂㅅ', '버석'): '밟는 소리', // "버섯"의 방언보다 부사
      };
      for (final MapEntry(key: (chosung, word), value: text) in expected.entries) {
        expect((await m.of(chosung, word))!.senses.first, contains(text), reason: word);
      }
      final both = (await m.of('ㅇㅇ', '유약'))!;
      expect(both.source, '국립국어원 표준국어대사전, 한국어기초사전');
      expect(both.senses, contains(startsWith('‘유약하다’의 어근. ')));
    });

    test('앱에서 읽는 경로로 뜻을 찾는다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final m = WordMeanings();
      expect((await m.of('ㅇㅍ', '악플'))!.source, '국립국어원 우리말샘');
      expect((await m.of('ㅇㄱ', '인강'))!.senses.first, contains('인터넷 강의'));
      expect((await m.of('ㅅㅅ', '사슴'))!.source, '국립국어원 한국어기초사전');
      expect((await m.of('ㄷㄱ', '다감'))!.senses.first, contains('감정'));
      expect((await m.of('ㄷㄱ', '두근'))!.senses.first, contains('두근거리다'));
      expect(await m.of('ㅈㅊ', '저초'), isNull);
    });

    test('사전에 흔한 뜻이 없는 단어는 직접 쓴 뜻이 먼저 나온다', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final m = WordMeanings();
      final some = (await m.of('ㅆㄴ', '썸남'))!;
      expect(some.source, '초성퀴즈');
      expect(some.senses, hasLength(1));
      final honey = (await m.of('ㄱㄲ', '개꿀'))!;
      expect(honey.source, '초성퀴즈, 국립국어원 표준국어대사전');
      expect(honey.senses.first, contains('큰 이득'));
      expect(honey.senses.last, contains('벌집'));
      expect((await m.of('ㅇㄲ', '영끌'))!.source, '초성퀴즈'); // 사전 풀이를 빼고 하나로 합쳤다
    });

    test('요즘 말은 인정하고, 비하와 성적 표현, 방언은 인정하지 않는다', () {
      for (final (c, w) in [('ㅇㅍ', '악플'), ('ㄷㅎ', '덕후'), ('ㅇㄱ', '인강'), ('ㅆㄴ', '썸남'), ('ㅃㄱ', '뽑기'), ('ㅊㅂ', '차박')]) {
        expect(dictionary.isValid(c, w), isTrue, reason: w);
      }
      // 제보받은 단어: 어근과 표준국어대사전의 지명
      for (final (c, w) in [
        ('ㅅㅈ', '새재'),
        ('ㅌㅅ', '튼살'),
        ('ㄷㄱ', '두근'),
        ('ㄷㄱ', '다감'),
        ('ㅅㅈ', '솔직'),
        ('ㄴㄴ', '낙낙'),
        ('ㅎㄹ', '해롱'),
      ]) {
        expect(dictionary.isValid(c, w), isTrue, reason: w);
      }
      for (final (c, w) in [
        ('ㅅㅍ', '섹파'),
        ('ㅇㄴ', '왜놈'),
        ('ㅁㄱ', '모고'),
        ('ㅅㄴ', '상놈'),
        ('ㅈㄴ', '중놈'),
        ('ㅁㅃ', '물뽕'),
        ('ㅇㅎ', '약하'),
        ('ㅇㅎ', '의희'),
        ('ㅈㅅ', '조스'),
      ]) {
        expect(dictionary.isValid(c, w), isFalse, reason: w);
      }
    });

    test('사전 링크에 단어가 들어간다', () {
      final url = WordMeanings.dictionaryUrl('윤슬');
      expect(url.queryParameters['query'], '윤슬');
      expect(url.toString(), contains(Uri.encodeQueryComponent('윤슬', encoding: utf8)));
    });
  });

  testWidgets('결과 화면에서 단어를 누르면 뜻이나 사전 안내가 나온다', (tester) async {
    await pump(
      tester,
      const ResultScreen(
        mode: GameMode.practice,
        chosung: 'ㄱㅅ',
        words: ['감사', '각사'],
        score: 3,
        endReason: EndReason.timeUp,
        justFinished: false,
      ),
    );
    await tester.tap(find.text('감사'));
    await tester.pumpAndSettle();
    expect(find.text('1. 고맙게 여김.'), findsOneWidget);
    expect(find.text('2. 자세히 살펴봄.'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('각사'));
    await tester.pumpAndSettle();
    expect(find.textContaining('뜻풀이가 없어요'), findsOneWidget);
    expect(find.text('우리말샘에서 자세히 보기'), findsOneWidget);
  });

  group('없는 단어 제보', () {
    test('대명사와 수사도 인정하고, 동사와 부사는 인정하지 않는다', () {
      for (final (c, w) in [('ㄷㅅ', '다섯'), ('ㄴㅎ', '너희'), ('ㅇㄱ', '이것'), ('ㄸㅁ', '때문')]) {
        expect(dictionary.isValid(c, w), isTrue, reason: w);
        expect(dictionary.isCommon(c, w), isTrue, reason: w);
      }
      for (final (c, w) in [('ㅁㄷ', '먹다'), ('ㄷㅇ', '더욱'), ('ㅁㄷ', '모든')]) {
        expect(dictionary.isValid(c, w), isFalse, reason: w);
      }
    });

    test('없다고 나온 단어를 한 번씩만 모으고, 오타와 초성이 다른 단어는 넣지 않는다', () {
      List<String>? saved;
      final g = GameController(chosung: 'ㄱㅅ', dictionary: dictionary, onRecordChanged: (_, r) => saved = r)..start();
      for (final w in ['감', '사과', '감사', '갬숙', '갬숙', '갬속']) {
        g.submit(w);
      }
      expect(g.rejected, ['갬숙', '갬속']);
      expect(saved, ['갬숙', '갬속']);
      expect(g.lives, 0);
      g.dispose();
    });

    test('기록에 저장되고, 1.1까지의 기록도 읽는다', () async {
      final date = DateTime.utc(2026, 12, 22);
      await services.records.saveDaily(date, DailyRecord(chosung: 'ㄱㅅ', words: ['감사'], rejected: ['갬숙']));
      expect(services.records.dailyFor(date)!.rejected, ['갬숙']);
      final old = DailyRecord.fromJson({
        'c': 'ㄱㅅ',
        'w': ['감사'],
      });
      expect(old.rejected, isEmpty);
      expect(old.score, 1, reason: '이미 랭킹에 올라간 점수 그대로');
    });

    testWidgets('결과 화면에 보이고, 없을 때는 나오지 않는다', (tester) async {
      Widget result(List<String> rejected) => ResultScreen(
        key: UniqueKey(),
        mode: GameMode.practice,
        chosung: 'ㄱㅅ',
        words: const ['감사'],
        score: 1,
        rejected: rejected,
        endReason: EndReason.timeUp,
        justFinished: false,
      );
      await pump(tester, result(const []));
      expect(find.text('사전에 없던 단어'), findsNothing);
      await pump(tester, result(const ['갬숙']));
      expect(find.text('사전에 없던 단어'), findsOneWidget);
      expect(find.text('갬숙'), findsOneWidget);
      expect(find.text('제보하기'), findsNothing, reason: '받을 곳이 없는 빌드에서는 버튼을 보여주지 않는다');
    });
  });

  group('랭킹 목록 만들기', () {
    test('ID로 나를 찾고, 이름과 점수가 같은 다른 사람은 나로 보지 않는다', () {
      final r = PlayGamesLeaderboardService.buildDailyRanking([
        score(1, 9, '하늘', 'a'),
        score(1, 9, '하늘', 'b'),
      ], score(1, 9, '하늘', 'b'));
      expect(r.top.map((e) => e.isMe), [false, true]);
      expect(r.me!.isMe, isTrue);
    });

    test('내 기록이 없으면 아무도 나로 표시하지 않는다', () {
      final r = PlayGamesLeaderboardService.buildDailyRanking([score(1, 9, '하늘', null)], null);
      expect(r.top.single.isMe, isFalse);
      expect(r.me, isNull);
    });
  });

  group('랭킹 화면', () {
    testWidgets('상위권 밖이면 내 순위를 따로 보여준다', (tester) async {
      leaderboard.ranking = const DailyRanking(
        top: [RankEntry(rank: 1, name: '하늘', score: 20)],
        me: RankEntry(rank: 31, name: '바다', score: 4, isMe: true),
      );
      await pump(tester, const RankingScreen());
      expect(find.text('하늘'), findsOneWidget);
      expect(find.text('31위'), findsOneWidget);
      expect(find.text('바다 (나)'), findsOneWidget);
    });

    testWidgets('도전 전에는 초성을 가린다', (tester) async {
      leaderboard.ranking = const DailyRanking(top: []);
      await pump(tester, const RankingScreen());
      expect(find.text('?'), findsNWidgets(2));
      expect(find.text('아직 오늘 기록이 없어요'), findsOneWidget);
      expect(find.textContaining('도전하면 내 순위가'), findsOneWidget);
    });

    testWidgets('못 불러오면 다시 시도할 수 있다', (tester) async {
      await pump(tester, const RankingScreen());
      expect(find.text('순위를 불러오지 못했어요'), findsOneWidget);
      leaderboard.ranking = const DailyRanking(top: [RankEntry(rank: 1, name: '하늘', score: 20)]);
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      await tester.pump();
      expect(find.text('하늘'), findsOneWidget);
    });

    testWidgets('랭킹 버튼을 연달아 눌러도 한 번만 열리고, 닫은 뒤 다시 열린다', (tester) async {
      leaderboard.ranking = const DailyRanking(top: []);
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(onPressed: () => openRanking(context, services), child: const Text('랭킹')),
        ),
      );
      await tester.tap(find.text('랭킹'));
      await tester.tap(find.text('랭킹'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RankingScreen, skipOffstage: false), findsOneWidget);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RankingScreen), findsNothing);
      await tester.tap(find.text('랭킹'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(RankingScreen), findsOneWidget);
    });
  });
}
