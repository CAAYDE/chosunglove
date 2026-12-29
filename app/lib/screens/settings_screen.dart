import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../config.dart';
import '../core/theme/app_theme.dart';
import '../game/daily_reminders.dart';
import '../game/daily_schedule.dart';
import '../widgets/how_to_play_dialog.dart';
import 'contact_screen.dart';
import 'license_screen.dart';
import 'share_sheet.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final settings = services.settings;

    // 오늘 결과 공유 (오늘의 초성을 했을 때만)
    final gameDate = DailySchedule.gameDate();
    final record = services.records.dailyFor(gameDate);
    final chosung = services.schedule.chosungFor(gameDate);

    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          children: [
            // 줄 전체가 아니라 스위치를 눌렀을 때만 바뀌도록 ListTile + Switch 조합
            ListTile(
              title: const Text('효과음'),
              trailing: Switch(value: settings.sound, onChanged: (v) => settings.sound = v),
            ),
            ListTile(
              title: const Text('진동'),
              trailing: Switch(value: settings.haptics, onChanged: (v) => settings.haptics = v),
            ),
            if (services.reminders.supported) _ReminderTile(reminders: services.reminders),
            const Divider(color: Palette.line),
            ListTile(
              title: const Text('게임 방법'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showHowToPlayDialog(context, confirmLabel: '확인'),
            ),
            ListTile(
              title: const Text('오늘 결과 공유하기'),
              subtitle: record == null ? const Text('오늘의 초성을 하면 공유할 수 있어요') : null,
              trailing: const Icon(Icons.chevron_right),
              enabled: record != null,
              onTap: record == null
                  ? null
                  : () => showShareSheet(
                      context,
                      daily: true,
                      chosung: chosung,
                      score: record.score,
                      rareFlags: [for (final w in record.words) !services.dictionary.isCommon(chosung, w)],
                      rank: services.leaderboard.enabled ? services.leaderboard.loadMyDailyRank() : null,
                    ),
            ),
            const Divider(color: Palette.line),
            ListTile(
              title: const Text('문의하기'),
              trailing: const Icon(Icons.chevron_right),
              enabled: AppConfig.contactEmail.isNotEmpty,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ContactScreen())),
            ),
            ListTile(
              title: const Text('개인정보처리방침'),
              trailing: const Icon(Icons.chevron_right),
              enabled: AppConfig.privacyPolicyUrl.isNotEmpty,
              onTap: () => launchUrl(Uri.parse(AppConfig.privacyPolicyUrl), mode: LaunchMode.externalApplication),
            ),
            if (services.usage.available)
              ListTile(
                title: const Text('사용 기록 보내기'),
                subtitle: const Text('입력한 단어는 보내지 않아요'),
                trailing: Switch(value: settings.usageLog, onChanged: services.usage.setOn),
              ),
            _AdPrivacyTile(services: services),
            ListTile(
              title: const Text('라이선스'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LicenseScreen())),
            ),
          ],
        ),
      ),
    );
  }
}

/// 알림 스위치. 휴대폰 설정에서 막혀 있으면 꺼진 것으로 보여 주고, 켜려 하면 휴대폰 설정으로 안내한다.
class _ReminderTile extends StatefulWidget {
  const _ReminderTile({required this.reminders});

  final DailyReminders reminders;

  @override
  State<_ReminderTile> createState() => _ReminderTileState();
}

class _ReminderTileState extends State<_ReminderTile> with WidgetsBindingObserver {
  bool _allowed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 휴대폰 설정에서 바꾸고 돌아왔을 때 다시 확인한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final allowed = await widget.reminders.gate.allowedBySystem();
    if (mounted) setState(() => _allowed = allowed);
  }

  Future<void> _set(bool on) async {
    if (!on) {
      await widget.reminders.turnOff();
      if (mounted) setState(() {});
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final allowed = await widget.reminders.turnOn();
    if (!mounted) return;
    setState(() => _allowed = allowed);
    if (allowed) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text('휴대폰 설정에서 알림을 허용해 주세요'),
        action: SnackBarAction(label: '설정 열기', onPressed: widget.reminders.gate.openSystemSettings),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: const Text('알림'),
      subtitle: const Text('매일 오후 4시 새 초성, 연속 기록이 끊기기 전'),
      trailing: Switch(value: widget.reminders.enabled && _allowed, onChanged: _set),
    );
  }
}

/// "광고 개인정보 설정": 이용자 동의를 다시 관리해야 하는 지역(EEA, 영국 등)에서만 보인다.
/// 한국에서는 보통 숨겨져 있다.
class _AdPrivacyTile extends StatefulWidget {
  const _AdPrivacyTile({required this.services});

  final AppServices services;

  @override
  State<_AdPrivacyTile> createState() => _AdPrivacyTileState();
}

class _AdPrivacyTileState extends State<_AdPrivacyTile> {
  // 설정 화면이 다시 그려질 때마다 새로 묻지 않도록 한 번만 확인한다
  late final Future<bool> _required = widget.services.ads.privacyOptionsRequired();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _required,
      builder: (context, snapshot) {
        if (snapshot.data != true) return const SizedBox.shrink();
        return ListTile(
          title: const Text('광고 개인정보 설정'),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.services.ads.showPrivacyOptions,
        );
      },
    );
  }
}
