import 'package:material_ui/material_ui.dart';

import '../core/feedback/feedback.dart';
import '../core/theme/app_theme.dart';
import '../game/records.dart';
import '../widgets/streak_widgets.dart';

/// 7일마다, 그리고 30일과 100일마다 화면을 덮는 축하 연출. 닫히면 끝난다.
/// 화면을 누르면 바로 마지막 모습으로 넘어간다.
Future<void> showStreakCelebration(
  BuildContext context, {
  required int streak,
  required List<StreakDay> days,
  required String message,
  required Fx fx,
  required void Function(BuildContext context) onShare,
}) {
  final still = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: Duration(milliseconds: still ? 0 : 280),
      reverseTransitionDuration: Duration(milliseconds: still ? 0 : 200),
      pageBuilder: (_, _, _) =>
          _StreakCelebration(streak: streak, days: days, message: message, fx: fx, onShare: onShare),
      transitionsBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

class _StreakCelebration extends StatefulWidget {
  const _StreakCelebration({
    required this.streak,
    required this.days,
    required this.message,
    required this.fx,
    required this.onShare,
  });

  final int streak;
  final List<StreakDay> days;
  final String message;
  final Fx fx;
  final void Function(BuildContext context) onShare;

  @override
  State<_StreakCelebration> createState() => _StreakCelebrationState();
}

class _StreakCelebrationState extends State<_StreakCelebration> with SingleTickerProviderStateMixin {
  // 연출 순서 (밀리초). 앞의 280은 화면이 올라오는 시간.
  static const _length = 2900.0;
  static const _landAt = 990.0;
  static const _finaleAt = 1250.0;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _length.toInt()),
  )..addListener(_sounds);
  bool _started = false;
  bool _landed = false;
  bool _finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _skip();
    } else {
      _anim.forward();
    }
  }

  void _sounds() {
    final ms = _anim.value * _length;
    if (!_landed && ms >= _landAt) {
      _landed = true;
      widget.fx.success();
    }
    if (!_finished && ms >= _finaleAt) {
      _finished = true;
      widget.fx.start();
    }
  }

  void _skip() {
    _landed = _finished = true;
    _anim.value = 1;
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final confetti = switch (widget.streak) {
      final s when s % 100 == 0 => 90,
      30 => 65,
      _ => 40,
    };
    return Scaffold(
      backgroundColor: Palette.accent,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => widget.onShare(context), child: const Text('자랑하기')),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('계속하기')),
              ),
            ],
          ),
        ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: AnimatedBuilder(
          animation: _anim,
          builder: (context, _) {
            final ms = _anim.value * _length;
            double hop(double delay) =>
                ChosungBuddies.hopAt(phase(ms, 280 + delay, 800 + delay)) +
                ChosungBuddies.hopAt(phase(ms, _finaleAt + delay, _finaleAt + 560 + delay)) * 1.25;
            return CustomPaint(
              foregroundPainter: ConfettiPainter(t: phase(ms, _finaleAt, _length), count: confetti),
              child: SafeArea(
                child: Center(
                  // 작은 화면이나 큰 글씨에서도 잘리지 않게 통째로 줄인다
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: MediaQuery.sizeOf(context).width,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 48, 26, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ChosungBuddies(happy: ms >= _finaleAt, hop: (hop(0), hop(70))),
                            const SizedBox(height: 12),
                            // 이미 큰 숫자라 기기 글자 크기를 따라 더 키우지 않는다
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: MediaQuery.withNoTextScaling(
                                child: RollingNumber(
                                  value: widget.streak,
                                  t: phase(ms, 480, 860),
                                  style: const TextStyle(
                                    fontSize: 140,
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            const Text('일 연속', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 24),
                            Container(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                              decoration: BoxDecoration(color: Palette.paper, borderRadius: BorderRadius.circular(24)),
                              child: StreakWeek(
                                days: widget.days,
                                plant: phase(ms, 780, 1200),
                                labelColor: Palette.ink,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              widget.message,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
