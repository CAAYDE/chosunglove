import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../game/records.dart';

const _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

/// 월요일이 1, 일요일이 7인 [DateTime.weekday]를 요일 글자로.
String weekdayLabel(DateTime date) => _weekdays[date.weekday % 7];

/// 잔디 한 칸. 점수가 높을수록 진하고, 보호권으로 넘긴 날은 방패.
class GrassCell extends StatelessWidget {
  const GrassCell({super.key, required this.day, required this.size, this.empty = false});

  final StreakDay day;
  final double size;

  /// 아직 심기 전 모습 (연출에서 오늘 칸이 비어 있을 때).
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final level = empty ? null : day.level;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: level == null ? Palette.line : Palette.grass[level],
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: !empty && day.kind == StreakDayKind.shield
          ? Icon(Icons.shield_rounded, size: size * 0.6, color: Palette.inkSoft)
          : null,
    );
  }
}

/// 최근 7일. 마지막 칸이 오늘이고 [plant]가 0에서 1로 가며 심긴다.
class StreakWeek extends StatelessWidget {
  const StreakWeek({super.key, required this.days, this.plant = 1, this.labelColor = Palette.inkSoft});

  final List<StreakDay> days;
  final double plant;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 7.0;
        final size = math.min(48.0, (box.maxWidth - gap * (days.length - 1)) / days.length);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (i, day) in days.indexed)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (i < days.length - 1) GrassCell(day: day, size: size) else _planted(day, size),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: size,
                    child: Text(
                      i < days.length - 1 ? weekdayLabel(day.date) : '오늘',
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.visible,
                      softWrap: false,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: labelColor),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _planted(StreakDay day, double size) {
    // 위에서 떨어져 납작해졌다가 튀어 오른다
    final drop = Curves.easeIn.transform((plant / 0.5).clamp(0.0, 1.0));
    final squash = plant < 0.5 ? 0.0 : math.sin((plant - 0.5) * 2 * math.pi * 1.5) * (1 - plant) * 0.55;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GrassCell(day: day, size: size, empty: true),
        if (plant > 0)
          Transform.translate(
            offset: Offset(0, -34 * (1 - drop)),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values((0.4 + 0.6 * drop) + squash, (0.4 + 0.6 * drop) - squash, 1),
              child: GrassCell(day: day, size: size),
            ),
          ),
      ],
    );
  }
}

/// 연속 일수. [t]가 0에서 1로 가며 어제까지의 숫자가 밀려 올라가고 새 숫자가 튀어 오른다.
class RollingNumber extends StatelessWidget {
  const RollingNumber({super.key, required this.value, required this.style, this.t = 1});

  final int value;
  final TextStyle style;
  final double t;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.textScalerOf(context).scale(style.fontSize!) * 0.9;
    final up = Curves.easeOutBack.transform(t);
    return Semantics(
      label: '$value',
      excludeSemantics: true,
      child: Transform.scale(
        scale: 1 + math.sin(t * math.pi) * 0.15,
        child: ClipRect(
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (t < 1)
                Opacity(
                  opacity: (1 - t * 2).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, -height * t),
                    child: Text('${value - 1}', style: style),
                  ),
                ),
              Opacity(
                opacity: (t * 2).clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, height * (1 - up)),
                  child: Text('$value', style: style),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 눈 달린 ㅊㅅ 타일. [hop]은 -1(눌림)에서 1(가장 높이 뜀)까지.
class ChosungBuddies extends StatelessWidget {
  const ChosungBuddies({super.key, this.size = 88, this.happy = false, this.hop = (0, 0)});

  final double size;
  final bool happy;
  final (double, double) hop;

  /// 0에서 1까지 가는 동안 웅크렸다가 뛰어올라 착지하는 움직임.
  static double hopAt(double t) {
    if (t <= 0 || t >= 1) return 0;
    if (t < 0.2) return -math.sin(t / 0.2 * math.pi / 2);
    if (t < 0.8) return math.sin((t - 0.2) / 0.6 * math.pi);
    return -math.sin((t - 0.8) / 0.2 * math.pi) * 0.8;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _tile('ㅊ', Palette.card, Palette.ink, hop.$1, -1),
        SizedBox(width: size * 0.12),
        _tile('ㅅ', Palette.ink, Colors.white, hop.$2, 1),
      ],
    ),
  );

  Widget _tile(String letter, Color color, Color ink, double h, int side) {
    final air = math.max(0.0, h);
    final press = math.max(0.0, -h);
    return Transform.translate(
      offset: Offset(0, -size * 0.5 * air),
      child: Transform.rotate(
        angle: side * 0.1 * air,
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.diagonal3Values(1 + 0.14 * press - 0.06 * air, 1 - 0.18 * press + 0.08 * air, 1),
          child: Padding(
            padding: EdgeInsets.only(top: size * 0.16),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: size,
                  height: size,
                  alignment: const Alignment(0, 0.25),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.24)),
                  child: Text(
                    letter,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(fontSize: size * 0.52, fontWeight: FontWeight.w800, color: ink, height: 1),
                  ),
                ),
                for (final x in [0.14, 0.54])
                  Positioned(
                    left: size * x,
                    top: -size * 0.16,
                    child: CustomPaint(size: Size.square(size * 0.32), painter: _EyePainter(happy)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EyePainter extends CustomPainter {
  const _EyePainter(this.happy);

  final bool happy;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r * 1.22, Paint()..color = Palette.ink);
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    if (!happy) {
      canvas.drawCircle(c + Offset(0, r * 0.05), r * 0.45, Paint()..color = Palette.ink);
      return;
    }
    canvas.drawArc(
      Rect.fromCircle(center: c + Offset(0, r * 0.25), radius: r * 0.5),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = Palette.ink
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * 0.28,
    );
  }

  @override
  bool shouldRepaint(_EyePainter old) => old.happy != happy;
}

/// 색종이. [t]가 0에서 1로 가며 가운데에서 터져 떨어진다.
class ConfettiPainter extends CustomPainter {
  ConfettiPainter({required this.t, required this.count});

  final double t;
  final int count;

  static const _colors = [Palette.ink, Colors.white, Color(0xFFFFC53D), Palette.good, Color(0xFFFFE3DA)];

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final random = math.Random(7); // 매 프레임 같은 조각을 그리도록 고정
    final origin = Offset(size.width / 2, size.height * 0.42);
    final spread = Curves.easeOutCubic.transform(t);
    for (var i = 0; i < count; i++) {
      final angle = random.nextDouble() * math.pi * 2;
      final distance = 110 + random.nextDouble() * 250;
      final side = 8 + random.nextDouble() * 8;
      final spin = (random.nextDouble() - 0.5) * 14;
      final p =
          origin +
          Offset(math.cos(angle) * distance * spread, (math.sin(angle) * distance - 110) * spread + 460 * t * t);
      canvas
        ..save()
        ..translate(p.dx, p.dy)
        ..rotate(angle + spin * t)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: side, height: side),
            Radius.circular(side * 0.28),
          ),
          Paint()..color = _colors[i % _colors.length].withValues(alpha: ((1 - t) * 3).clamp(0.0, 1.0)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(ConfettiPainter old) => old.t != t || old.count != count;
}

/// [ms]가 [from]에서 [to]까지 가는 동안 0에서 1.
double phase(double ms, double from, double to) => ((ms - from) / (to - from)).clamp(0.0, 1.0);
