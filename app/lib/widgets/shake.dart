import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// 오답 시 젤리처럼 좌우로 흔드는 래퍼. [ShakeController.shake]로 실행.
class ShakeController extends ChangeNotifier {
  void shake() => notifyListeners();
}

class Shake extends StatefulWidget {
  const Shake({super.key, required this.controller, required this.child});

  final ShakeController controller;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_run);
  }

  void _run() => _anim.forward(from: 0);

  @override
  void dispose() {
    widget.controller.removeListener(_run);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final t = _anim.value;
        final dx = math.sin(t * math.pi * 6) * 12 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
