import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

/// 큰 초성 타일. 처음 나타날 때 말랑하게 튀어나온다.
class ChosungTiles extends StatelessWidget {
  const ChosungTiles({super.key, required this.chosung, this.size = 88, this.dark = true});

  /// 아직 공개하지 않은 초성 자리에 넣는 값. 공개되면 타일이 새로 튀어나온다.
  static const hidden = '??';

  final String chosung;
  final double size;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final letters = chosung.characters.toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < letters.length; i++)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: size * 0.06),
            child: TweenAnimationBuilder<double>(
              key: ValueKey('$chosung-$i'),
              tween: Tween(begin: 0.4, end: 1),
              duration: Duration(milliseconds: 600 + i * 120),
              curve: Curves.elasticOut,
              builder: (context, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark ? Palette.ink : Palette.paper,
                  borderRadius: BorderRadius.circular(size * 0.24),
                ),
                child: Text(
                  letters[i],
                  style: TextStyle(
                    fontSize: size * 0.52,
                    fontWeight: FontWeight.w800,
                    color: dark ? Colors.white : Palette.ink,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
