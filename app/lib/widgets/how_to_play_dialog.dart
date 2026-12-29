import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// 게임 방법 안내. 첫 실행 때 한 번 자동으로 뜨고, 설정에서 다시 볼 수 있다.
Future<void> showHowToPlayDialog(BuildContext context, {String confirmLabel = '시작하기'}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('게임 방법', style: TextStyle(fontWeight: FontWeight.w800)),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Rule(title: '초성에 맞는 2글자 단어를 입력하세요', body: '사전에 있는 명사면 돼요. "다섯"이나 "솔직" 같은 말도 돼요. 60초 동안 최대한 많이!'),
            _Rule(title: '희귀 단어는 2점', body: '흔한 단어는 1점, 잘 안 쓰는 단어는 2점이에요. 희귀 단어는 주황색으로 보여요.'),
            _Rule(title: '목숨은 3개', body: '사전에 없는 단어를 내면 목숨이 하나 줄어요.'),
            _Rule(title: '오타는 괜찮아요', body: '초성이 다르거나 2글자가 아니면 벌칙 없이 다시 입력하면 돼요.'),
            _Rule(title: '오늘의 초성은 하루 한 번', body: '매일 오후 4시에 새 초성이 열려요. 더 하고 싶으면 연습 모드로!'),
          ],
        ),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.pop(ctx),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}

class _Rule extends StatelessWidget {
  const _Rule({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Palette.ink),
          ),
          const SizedBox(height: 2),
          Text(body, style: const TextStyle(fontSize: 14, height: 1.45, color: Palette.inkSoft)),
        ],
      ),
    );
  }
}
