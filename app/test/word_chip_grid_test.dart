import 'package:chosung_game/widgets/word_chip.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, double width, {double scale = 1}) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: WordChipGrid(chips: [for (var i = 0; i < 11; i++) const WordChip(word: '단어', fill: true)]),
        ),
      ),
    ),
  );

  /// 첫 줄의 칩 수와, 첫 줄이 끝나는 위치.
  (int, double) firstRow(WidgetTester tester) {
    final rects = [for (var i = 0; i < 11; i++) tester.getRect(find.byType(WordChip).at(i))];
    final row = rects.where((r) => r.top == rects.first.top).toList();
    return (row.length, row.last.right);
  }

  testWidgets('폰에서는 폭과 상관없이 5개가 꽉 찬다', (tester) async {
    for (final screen in [360.0, 376.0, 384.0, 411.0, 430.0]) {
      await pump(tester, screen - 40);
      final (count, right) = firstRow(tester);
      expect(count, 5, reason: '화면 폭 $screen');
      expect(right, closeTo(screen - 40, 0.1));
    }
  });

  testWidgets('글자를 크게 키우면 줄당 수를 줄여 글자가 잘리지 않는다', (tester) async {
    await pump(tester, 320, scale: 2);
    final (count, right) = firstRow(tester);
    expect(count, lessThan(5));
    expect(right, closeTo(320, 0.1));
    expect(tester.getSize(find.byType(WordChip).first).width, greaterThanOrEqualTo(17 * 2 * 2));
  });

  test('넓은 화면에서는 열이 늘어난다', () {
    expect(WordChipGrid.columnsFor(760, 17), greaterThan(5));
  });
}
