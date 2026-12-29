import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../core/leaderboard/leaderboard_service.dart';
import '../core/theme/app_theme.dart';
import '../game/records.dart';
import '../widgets/share_card.dart';
import '../widgets/streak_share_card.dart';

/// 결과 공유 시트: 카드 미리보기와 "이미지로 공유" 버튼.
///
/// [rank]가 있으면 순위를 불러오는 대로 카드에 넣는다 (못 불러오면 순위 없이).
Future<void> showShareSheet(
  BuildContext context, {
  required bool daily,
  required String chosung,
  required int score,
  required List<bool> rareFlags,
  Future<MyRank?>? rank,
}) => _show(
  context,
  title: '결과 공유하기',
  card: FutureBuilder<MyRank?>(
    future: rank,
    builder: (context, snapshot) =>
        ShareCard(daily: daily, chosung: chosung, score: score, rareFlags: rareFlags, rank: snapshot.data?.rank),
  ),
);

/// 연속 기록 자랑하기 시트.
Future<void> showStreakShareSheet(BuildContext context, {required int streak, required List<StreakDay> days}) => _show(
  context,
  title: '연속 기록 자랑하기',
  card: StreakShareCard(streak: streak, days: days),
);

Future<void> _show(BuildContext context, {required String title, required Widget card}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Palette.card,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => _ShareSheet(title: title, card: card),
);

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.title, required this.card});

  final String title;
  final Widget card;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  /// 1080px 너비 이미지
  static const _pixelRatio = 1080 / ShareCard.width;

  Future<void> _shareImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final boundary = _cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: _pixelRatio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('이미지 변환 실패');
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png')],
          fileNameOverrides: ['chosung_quiz.png'],
        ),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('공유 실패: $e');
      if (mounted) {
        // 시트 아래 화면에 안내가 뜨므로, 시트를 닫아야 보인다
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(const SnackBar(content: Text('공유하지 못했어요. 다시 시도해 주세요')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Palette.line, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            // 기기 글자 크기 설정과 상관없이 늘 같은 카드 이미지가 나오게 한다 (큰 글씨에서 줄이 잘리는 것 방지)
            RepaintBoundary(
              key: _cardKey,
              child: MediaQuery.withNoTextScaling(child: widget.card),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _shareImage,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('이미지로 공유'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
