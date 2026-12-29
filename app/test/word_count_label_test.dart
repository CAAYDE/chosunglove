import 'package:chosung_game/widgets/share_card.dart';
import 'package:chosung_game/widgets/word_count_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('일반 단어와 희귀 단어 수를 나눠 보여준다', () {
    expect(wordCountLabel(total: 23, rare: 7), '일반 단어 16개 + 희귀 단어 7개');
    expect(wordCountLabel(total: 5, rare: 0), '일반 단어 5개');
    expect(wordCountLabel(total: 3, rare: 3), '희귀 단어 3개');
  });

  testWidgets('공유 카드: 단어가 많고 순위가 길어도 넘치지 않는다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SingleChildScrollView(
            child: ShareCard(
              daily: true,
              chosung: 'ㄱㅈ',
              score: 180,
              rareFlags: [for (var i = 0; i < 120; i++) i.isEven],
              rank: 12345,
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('일반 단어 60개 + 희귀 단어 60개'), findsOneWidget);
    expect(find.text('현재 12345위'), findsOneWidget);
  });
}
