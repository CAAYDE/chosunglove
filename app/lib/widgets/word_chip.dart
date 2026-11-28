import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

enum WordChipStyle { found, rare, missed }

/// 단어 칩. [animate]면 말랑하게 튀어나온다.
class WordChip extends StatelessWidget {
  const WordChip({super.key, required this.word, this.style = WordChipStyle.found, this.animate = false});

  final String word;
  final WordChipStyle style;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (style) {
      WordChipStyle.found => (Palette.card, Palette.ink),
      WordChipStyle.rare => (Palette.accent.withValues(alpha: 0.12), Palette.accent),
      WordChipStyle.missed => (Palette.line.withValues(alpha: 0.6), Palette.inkSoft),
    };
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        word,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: fg),
      ),
    );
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
