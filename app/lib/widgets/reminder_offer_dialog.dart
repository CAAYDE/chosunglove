import 'package:material_ui/material_ui.dart';

import '../game/daily_reminders.dart';

/// 안드로이드 권한 창을 띄우기 전에 무엇을 보내는지 먼저 설명하고 묻는다.
Future<void> showReminderOffer(BuildContext context, DailyReminders reminders) async {
  await reminders.markOffered();
  if (!context.mounted) return;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('새 초성이 열리면 알려 드릴까요?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      content: const Text('매일 오후 4시에 새 초성 소식을 보내고,\n연속 기록이 끊기기 전에도 알려 드려요.\n설정에서 언제든 끌 수 있어요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('괜찮아요')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('알림 받기'),
        ),
      ],
    ),
  );
  if (accepted == true) await reminders.turnOn();
}
