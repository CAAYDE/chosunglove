import 'package:material_ui/material_ui.dart';

/// 새 버전을 다 받은 뒤 지금 다시 시작할지 묻는다.
Future<bool> showUpdateReadyDialog(BuildContext context) async {
  final restart = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('새 버전을 받았어요', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      content: const Text('앱을 다시 시작하면 바로 쓸 수 있어요.\n기록은 그대로 남아 있어요.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('나중에')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('다시 시작'),
        ),
      ],
    ),
  );
  return restart == true;
}
