import 'package:flutter/material.dart';

import '../config.dart';
import '../core/theme/app_theme.dart';
import 'chosung_tiles.dart';

/// 친구에게 보내는 결과 카드 (이미지로 저장해서 공유).
///
/// 찾은 단어는 답이 새지 않게 칸으로만 보여준다. 단어 하나가 한 칸, 희귀 단어는 주황색.
/// 날짜나 번호는 넣지 않는다: 하루가 오후 4시 기준이라 날짜가 헷갈리고,
/// 같은 문제인지는 초성 타일이 알려준다.
class ShareCard extends StatelessWidget {
  const ShareCard({
    super.key,
    required this.daily,
    required this.chosung,
    required this.score,
    required this.rareFlags,
    this.rank,
  });

  final bool daily;
  final String chosung;

  final int score;

  /// 찾은 순서대로, 희귀 단어면 true.
  final List<bool> rareFlags;

  /// 공유하는 시점의 순위 (오늘의 초성, 랭킹을 불러왔을 때만). 하루 동안 바뀌므로 "현재"로 표시.
  final int? rank;

  /// 카드 너비. 이미지로 저장할 때 3.375배 하면 1080px.
  static const width = 320.0;
  static const _square = 16.0;
  static const _gap = 5.0;
  static const _perRow = 10;

  /// 칸이 너무 많아지면 카드가 길어져서 이 수까지만 그린다.
  static const maxSquares = 60;

  @override
  Widget build(BuildContext context) {
    final words = rareFlags.length;
    final rareCount = rareFlags.where((r) => r).length;
    final squares = rareFlags.take(maxSquares).toList();
    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 36),
      decoration: BoxDecoration(color: Palette.paper, borderRadius: BorderRadius.circular(20)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            AppConfig.appName,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Palette.accent, height: 1.4),
          ),
          Text(
            daily ? '오늘의 초성' : '연습 모드',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Palette.ink, height: 1.4),
          ),
          const SizedBox(height: 20),
          ChosungTiles(chosung: chosung, size: 56),
          const SizedBox(height: 14),
          Text(
            '$score점',
            style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, color: Palette.ink, height: 1.15),
          ),
          if (words > 0 || rank != null) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (words > 0)
                  Text(
                    rareCount > 0 ? '단어 $words개, 희귀 $rareCount개' : '단어 $words개',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Palette.inkSoft),
                  ),
                if (words > 0 && rank != null) const SizedBox(width: 14),
                if (rank != null)
                  Text(
                    '현재 $rank위',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Palette.ink),
                  ),
              ],
            ),
          ],
          if (squares.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: _perRow * _square + (_perRow - 1) * _gap,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (final rare in squares)
                    Container(
                      width: _square,
                      height: _square,
                      decoration: BoxDecoration(
                        color: rare ? Palette.accent : Palette.ink.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
