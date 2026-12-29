import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../game/word_meanings.dart';

/// 결과 화면에서 단어를 누르면 뜻을 보여준다. 뜻 자료가 없는 단어는 사전 링크로 안내한다.
Future<void> showWordMeaning(
  BuildContext context,
  WordMeanings meanings, {
  required String chosung,
  required String word,
}) {
  final future = meanings.of(chosung, word);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Palette.paper,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _WordMeaningSheet(word: word, meanings: future),
  );
}

class _WordMeaningSheet extends StatelessWidget {
  const _WordMeaningSheet({required this.word, required this.meanings});

  final String word;
  final Future<WordMeaning?> meanings;

  Future<void> _openDictionary(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    var opened = false;
    try {
      opened = await launchUrl(WordMeanings.dictionaryUrl(word), mode: LaunchMode.externalApplication);
    } catch (_) {
      // 아래에서 안내한다
    }
    if (opened) return;
    if (navigator.mounted) navigator.pop(); // 안내가 시트에 가려지지 않게
    messenger?.showSnackBar(const SnackBar(content: Text('사전을 열지 못했어요')));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(word, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: FutureBuilder<WordMeaning?>(
                    future: meanings,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) return const SizedBox(height: 48);
                      final meaning = snapshot.data;
                      if (meaning == null) {
                        return const Text(
                          '앱에는 이 단어의 뜻풀이가 없어요.\n우리말샘에서 찾아볼 수 있어요.',
                          style: TextStyle(fontSize: 16, height: 1.55, color: Palette.inkSoft),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (i, text) in meaning.senses.indexed)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                meaning.senses.length == 1 ? text : '${i + 1}. $text',
                                style: const TextStyle(fontSize: 16, height: 1.55),
                              ),
                            ),
                          Text(
                            '출처: ${meaning.source}',
                            style: const TextStyle(fontSize: 12, height: 1.5, color: Palette.inkSoft),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton(onPressed: () => _openDictionary(context), child: const Text('우리말샘에서 자세히 보기')),
            ],
          ),
        ),
      ),
    );
  }
}
