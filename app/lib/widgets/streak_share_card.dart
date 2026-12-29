import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../core/theme/app_theme.dart';
import '../game/records.dart';
import 'share_card.dart';
import 'streak_widgets.dart';

/// 연속 기록을 자랑하는 카드 (이미지로 저장해서 공유). 날짜와 초성은 넣지 않는다.
class StreakShareCard extends StatelessWidget {
  const StreakShareCard({super.key, required this.streak, required this.days});

  final int streak;
  final List<StreakDay> days;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ShareCard.width,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 36),
      decoration: BoxDecoration(color: Palette.accent, borderRadius: BorderRadius.circular(20)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(AppConfig.appName, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.4)),
          const SizedBox(height: 16),
          const ChosungBuddies(size: 64, happy: true),
          const SizedBox(height: 6),
          Text(
            '$streak',
            style: const TextStyle(fontSize: 96, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15),
          ),
          const Text('일 연속', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Palette.paper, borderRadius: BorderRadius.circular(18)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [for (final d in days) GrassCell(day: d, size: 28)],
            ),
          ),
        ],
      ),
    );
  }
}
