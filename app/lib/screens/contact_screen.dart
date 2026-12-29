import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../config.dart';
import '../core/contact/contact_mail.dart';
import '../core/theme/app_theme.dart';
import '../game/game_controller.dart';
import '../game/hangul.dart';

/// 문의하기: 단어 제보(직접 입력해서 바로 보냄)와 메일 문의.
class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
  late final services = AppScope.of(context);
  final _input = TextEditingController();
  final _focus = FocusNode();
  String _message = '';
  Color _messageColor = Palette.inkSoft;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _report() {
    final word = normalizeInput(_input.text);
    if (!isHangulWord(word, GameController.wordLength)) {
      services.fx.soft();
      _say(word.isEmpty ? '제보할 단어를 입력해 주세요' : '2글자 한글 단어만 제보할 수 있어요', Palette.bad);
      _focus.requestFocus();
      return;
    }
    if (services.dictionary.isValid(toChoseong(word), word)) {
      services.fx.soft();
      _say("'$word' 단어는 이미 정답으로 인정돼요", Palette.inkSoft);
    } else if (services.wordReports.isReported(word)) {
      services.fx.soft();
      _say("'$word' 단어는 이미 제보했어요", Palette.inkSoft);
    } else {
      services.fx.tap();
      services.wordReports.report(word);
      _say("'$word' 단어를 제보했어요. 고마워요", Palette.good);
    }
    // 이어서 다른 단어도 제보할 수 있게 비우고 키보드는 그대로 둔다
    _input.clear();
  }

  void _say(String message, Color color) => setState(() {
    _message = message;
    _messageColor = color;
  });

  @override
  Widget build(BuildContext context) {
    final canReport = services.wordReports.enabled;
    return Scaffold(
      appBar: AppBar(title: const Text('문의하기')),
      // 버튼을 bottomNavigationBar에 두면 키보드에 가려져서 본문 맨 아래에 둔다
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  if (canReport) ...[
                    const _Section(title: '단어 제보', body: '있는 단어인데 없다고 나왔다면 알려 주세요.\n확인한 뒤 다음 업데이트에 반영할게요.'),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _input,
                      focusNode: _focus,
                      autocorrect: false,
                      // enableSuggestions: false는 쓰면 안 됨 (삼성 키보드에서 한글 입력이 막힌다. game_screen.dart 참고)
                      textInputAction: TextInputAction.send,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(
                        hintText: '2글자 단어',
                        // 입력한 글자와 헷갈리지 않게 가늘게
                        hintStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Palette.inkSoft),
                      ),
                      onSubmitted: (_) => _report(),
                      onEditingComplete: () {}, // 제보한 뒤에도 키보드 유지
                    ),
                    const SizedBox(height: 32),
                  ],
                  const _Section(title: '그 밖의 문의', body: '오류나 의견은 메일로 보내 주세요.'),
                  const SizedBox(height: 14),
                  OutlinedButton(
                    onPressed: () =>
                        openContactMail(context, email: AppConfig.contactEmail, appName: AppConfig.appName),
                    child: const Text('메일로 문의하기'),
                  ),
                ],
              ),
            ),
            if (canReport)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 글자를 크게 키운 폰에서 키보드가 올라오면 목록 안의 문구는 가려질 수 있어서 버튼 바로 위에 둔다
                    if (_message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _message,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.5,
                              fontWeight: FontWeight.w600,
                              color: _messageColor,
                            ),
                          ),
                        ),
                      ),
                    FilledButton(onPressed: _report, child: const Text('단어 제보하기')),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(body, style: const TextStyle(fontSize: 15, height: 1.5, color: Palette.inkSoft)),
    ],
  );
}
