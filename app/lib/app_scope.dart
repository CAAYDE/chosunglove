import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/ads/ad_config.dart';
import 'core/ads/ad_gate.dart';
import 'core/ads/admob_ads.dart';
import 'core/ads/rewarded_ad_gate.dart';
import 'core/analytics/firebase_usage_gate.dart';
import 'core/analytics/usage_log.dart';
import 'core/feedback/feedback.dart';
import 'core/leaderboard/leaderboard_config.dart';
import 'core/leaderboard/leaderboard_service.dart';
import 'core/notifications/notification_gate.dart';
import 'core/report/word_report_gate.dart';
import 'core/review/review_prompter.dart';
import 'core/settings/app_settings.dart';
import 'core/update/update_gate.dart';
import 'core/update/update_prompter.dart';
import 'game/daily_reminders.dart';
import 'game/daily_schedule.dart';
import 'game/daily_score_submitter.dart';
import 'game/practice_deck.dart';
import 'game/records.dart';
import 'game/word_dictionary.dart';
import 'game/word_meanings.dart';
import 'game/word_reporter.dart';

/// 앱 전역 서비스 묶음.
class AppServices {
  AppServices({
    required this.dictionary,
    required this.meanings,
    required this.schedule,
    required this.practiceDeck,
    required this.records,
    required this.settings,
    required this.fx,
    required this.ads,
    required this.review,
    required this.leaderboard,
    required this.dailySubmitter,
    required this.reminders,
    required this.updates,
    required this.wordReports,
    UsageLog? usage,
  }) : usage = usage ?? UsageLog(settings);

  final WordDictionary dictionary;
  final WordMeanings meanings;
  final DailySchedule schedule;
  final PracticeDeck practiceDeck;
  final Records records;
  final AppSettings settings;
  final Fx fx;
  final AdGate ads;
  final ReviewPrompter review;
  final LeaderboardService leaderboard;
  final DailyScoreSubmitter dailySubmitter;
  final DailyReminders reminders;
  final UpdatePrompter updates;
  final WordReporter wordReports;

  /// 받을 곳을 넣지 않으면 아무것도 보내지 않는다.
  final UsageLog usage;

  static Future<AppServices> init() async {
    final prefs = await SharedPreferences.getInstance();
    final results = await Future.wait([WordDictionary.load(), DailySchedule.load()]);
    final schedule = results[1] as DailySchedule;
    final settings = AppSettings(prefs);
    final records = Records(prefs);

    // 광고, 랭킹, 알림, 업데이트 안내는 안드로이드에서만 쓴다 (웹 미리보기, 테스트에서는 꺼짐)
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    final AdGate ads;
    if (isAndroid) {
      final startup = AdMobStartup();
      ads = RewardedAdGate(
        client: AdMobRewardedClient(startup),
        unitIds: AdConfig.unitIds,
        loadTimeout: AdConfig.loadTimeout,
        maxAge: AdConfig.adMaxAge,
        warmUpTask: startup.canRequestAds,
        privacyOptionsRequiredCheck: startup.privacyOptionsRequired,
        showPrivacyOptionsForm: startup.showPrivacyOptions,
      );
    } else {
      ads = const NoAdGate();
    }

    final LeaderboardService leaderboard = isAndroid && LeaderboardConfig.dailyLeaderboardId.isNotEmpty
        ? PlayGamesLeaderboardService(leaderboardId: LeaderboardConfig.dailyLeaderboardId)
        : const NoLeaderboardService();

    return AppServices(
      dictionary: results[0] as WordDictionary,
      meanings: WordMeanings(),
      schedule: schedule,
      practiceDeck: PracticeDeck(prefs, schedule.list),
      records: records,
      settings: settings,
      fx: Fx(settings),
      ads: ads,
      review: ReviewPrompter(prefs),
      leaderboard: leaderboard,
      dailySubmitter: DailyScoreSubmitter(records: records, leaderboard: leaderboard),
      reminders: DailyReminders(
        prefs,
        records: records,
        gate: isAndroid ? LocalNotificationGate() : const NoNotificationGate(),
      ),
      updates: UpdatePrompter(prefs, gate: isAndroid ? const PlayUpdateGate() : const NoUpdateGate()),
      wordReports: WordReporter(
        prefs,
        gate: isAndroid
            ? FirestoreWordReportGate(projectId: WordReportConfig.projectId, baseUrl: WordReportConfig.baseUrl)
            : const NoWordReportGate(),
        appVersion: () async {
          final info = await PackageInfo.fromPlatform();
          return '${info.version}+${info.buildNumber}';
        },
      ),
      usage: UsageLog(settings, gate: isAndroid && UsageLogConfig.enabled ? FirebaseUsageGate() : const NoUsageGate()),
    );
  }

  /// 다음 연습 초성 (오늘의 초성은 나오지 않는다).
  String nextPracticeChosung() => practiceDeck.next(today: schedule.chosungFor(DailySchedule.gameDate()));

  /// 첫 화면이 뜬 뒤에 부르는 백그라운드 준비 (시작 속도에 영향을 주지 않게).
  void startBackground() {
    unawaited(usage.start());
    unawaited(() async {
      try {
        await records.pruneOldDaily(DailySchedule.gameDate());
        ads.warmUp();
        await reminders.refresh();
        // 앱이 중간에 꺼져서 못 올린 오늘 점수가 있으면 올린다
        await dailySubmitter.flush();
        await wordReports.flush();
      } catch (_) {
        // 백그라운드 준비가 실패해도 게임에는 영향이 없다
      }
    }());
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
