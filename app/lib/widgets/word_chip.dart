import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

enum WordChipStyle { found, rare, missed }

/// 단어 칩. [animate]면 말랑하게 튀어나온다.
class WordChip extends StatelessWidget {
  const WordChip({
    super.key,
    required this.word,
    this.style = WordChipStyle.found,
    this.animate = false,
    this.fill = false,
    this.onTap,
  });

  static const double fontSize = 17;

  final String word;
  final WordChipStyle style;
  final bool animate;

  /// 부모가 정한 너비를 채운다 ([WordChipGrid]용). 글자는 가운데.
  final bool fill;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (style) {
      WordChipStyle.found => (Palette.card, Palette.ink),
      WordChipStyle.rare => (Palette.accent.withValues(alpha: 0.12), Palette.accent),
      WordChipStyle.missed => (Palette.line.withValues(alpha: 0.6), Palette.inkSoft),
    };
    Widget chip = Container(
      padding: EdgeInsets.symmetric(horizontal: fill ? 0 : 14, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        word,
        maxLines: 1,
        softWrap: false,
        textAlign: fill ? TextAlign.center : null,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, color: fg),
      ),
    );
    if (onTap != null) {
      chip = Semantics(
        button: true,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: chip),
      );
    }
    if (!animate) return chip;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.elasticOut,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: chip,
    );
  }
}

/// 2글자 단어 칩을 화면 폭에 꽉 차게 늘어놓는다. 오른쪽에 자투리 공간이 남지 않는다.
/// 폰에서는 한 줄에 5개, 넓은 화면에서는 더 많이, 글자를 크게 키운 기기에서는 더 적게.
class WordChipGrid extends StatelessWidget {
  const WordChipGrid({super.key, required this.chips});

  final List<WordChip> chips;

  static const double _gap = 8;
  static const _phoneColumns = 5;

  /// 이보다 넓어질 바에는 열을 늘린다.
  static const double _wideChip = 76;

  static int columnsFor(double width, double scaledFontSize) {
    final minChip = scaledFontSize * 2 + 12; // 2글자와 최소 여백
    final wanted = max(_phoneColumns, (width + _gap) ~/ (_wideChip + _gap));
    final fits = (width + _gap) ~/ (minChip + _gap);
    return max(1, min(wanted, fits));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = columnsFor(width, MediaQuery.textScalerOf(context).scale(WordChip.fontSize));
        // 소수점 오차로 마지막 칩이 다음 줄로 밀리지 않게 아주 조금 줄인다
        final chipWidth = (width - _gap * (columns - 1)) / columns - 0.01;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [for (final chip in chips) SizedBox(width: chipWidth, child: chip)],
        );
      },
    );
  }
}
