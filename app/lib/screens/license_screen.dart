import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../core/theme/app_theme.dart';

/// 사전 데이터 출처와 라이선스, 오픈소스 라이선스.
class LicenseScreen extends StatelessWidget {
  const LicenseScreen({super.key});

  static final _ccUrl = Uri.parse('https://creativecommons.org/licenses/by-sa/2.0/kr/');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('라이선스')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const _Section(
            title: '사전 데이터',
            children: [
              _Body('단어 판정과 뜻풀이에 국립국어원의 사전 자료를 사용했어요.'),
              SizedBox(height: 12),
              _Item(label: '표준국어대사전', value: '국립국어원'),
              _Item(label: '한국어기초사전', value: '국립국어원'),
              _Item(label: '우리말샘', value: '국립국어원'),
            ],
          ),
          _Section(
            title: '이용 조건',
            children: [
              const _Body('사전 자료는 크리에이티브 커먼즈 저작자표시-동일조건변경허락 2.0 대한민국 라이선스(CC BY-SA 2.0 KR)를 따라요.'),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: Palette.accent),
                  onPressed: () => launchUrl(_ccUrl, mode: LaunchMode.externalApplication),
                  child: const Text('라이선스 전문 보기'),
                ),
              ),
            ],
          ),
          const _Section(
            title: '바꾼 부분',
            children: [
              _Body(
                '게임에 맞게 두 글자 명사와 대명사, 수사, 어근만 골라냈고, 욕설처럼 게임에 어울리지 않는 단어는 일부 뺐어요. '
                '뜻풀이는 이 단어들의 것만 골라 순서를 정리하고, 긴 풀이는 줄이고, 오타를 고쳤어요. '
                '사전에 없는 요즘 뜻은 직접 쓰고 출처를 초성퀴즈로 표시했어요. '
                '이렇게 정리한 자료도 같은 라이선스를 따라요.',
              ),
            ],
          ),
          const _Section(
            title: '글꼴과 효과음',
            children: [
              _Item(label: 'Pretendard', value: 'SIL OFL 1.1'),
              _Item(label: '효과음 (Kenney)', value: 'CC0'),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => showLicensePage(context: context, applicationName: AppConfig.appName),
            child: const Text('오픈소스 라이선스 보기'),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 15, height: 1.55, color: Palette.inkSoft));
}

class _Item extends StatelessWidget {
  const _Item({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const Spacer(),
          Text(value, style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
        ],
      ),
    );
  }
}
