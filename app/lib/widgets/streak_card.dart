import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/feedback/feedback.dart';
import '../core/theme/app_theme.dart';
import '../game/records.dart';
import 'streak_widgets.dart';

/// 결과 화면의 연속 기록 카드. [animate]면 숫자가 하루 올라가고 오늘 칸이 심긴다.
class StreakCard extends StatefulWidget {
  const StreakCard({
    super.key,
    required this.streak,
    required this.days,
    required this.message,
    required this.fx,
    required this.animate,
    this.onShare,
  });

  final int streak;
  final List<StreakDay> days;
  final String message;
  final Fx fx;
  final bool animate;

  /// 기념일에만. 있으면 "자랑하기" 버튼을 보여준다.
  final VoidCallback? onShare;

  @override
  State<StreakCard> createState() => _StreakCardState();
}

class _StreakCardState extends State<StreakCard> with SingleTickerProviderStateMixin {
  static const _length = 750.0;

  /// 점수가 올라가는 것을 먼저 보여준다.
  static const _wait = Duration(milliseconds: 750);

  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  Timer? _timer;
  bool _started = false;
  bool _landed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.animate || MediaQuery.disableAnimationsOf(context)) {
      _anim.value = 1;
      return;
    }
    _anim.addListener(() {
      if (_landed || _anim.value * _length < 540) return;
      _landed = true;
      if (ModalRoute.of(context)?.isCurrent ?? true) widget.fx.success();
    });
    _timer = Timer(_wait, _anim.forward);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      decoration: BoxDecoration(color: Palette.card, borderRadius: BorderRadius.circular(24)),
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final ms = _anim.value * _length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 큰 글씨에서도 세 자리 수가 한 줄에 들어가게
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RollingNumber(
                      value: widget.streak,
                      t: phase(ms, 0, 380),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        color: Palette.accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text('일 연속', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              StreakWeek(days: widget.days, plant: phase(ms, 330, 750)),
              const SizedBox(height: 12),
              Text(widget.message, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.5)),
              if (widget.onShare != null) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: widget.onShare,
                  style: OutlinedButton.styleFrom(backgroundColor: Palette.paper),
                  child: Text('${widget.streak}일 기록 자랑하기'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
