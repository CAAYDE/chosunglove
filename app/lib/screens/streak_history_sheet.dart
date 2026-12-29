import 'package:material_ui/material_ui.dart';

import '../core/feedback/feedback.dart';
import '../core/theme/app_theme.dart';
import '../game/records.dart';
import '../widgets/streak_widgets.dart';

/// 홈에서 연속 참여를 누르면 나오는 8주 잔디.
Future<void> showStreakHistory(
  BuildContext context, {
  required Records records,
  required DateTime gameDate,
  required Fx fx,
}) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: Palette.paper,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _StreakHistory(records: records, gameDate: gameDate, fx: fx),
);

class _StreakHistory extends StatefulWidget {
  const _StreakHistory({required this.records, required this.gameDate, required this.fx});

  final Records records;
  final DateTime gameDate;
  final Fx fx;

  @override
  State<_StreakHistory> createState() => _StreakHistoryState();
}

class _StreakHistoryState extends State<_StreakHistory> with SingleTickerProviderStateMixin {
  static const _weeks = 8;

  /// 세로줄 하나가 일요일에서 토요일까지 한 주. 마지막 줄은 오늘까지만 찬다.
  late final List<StreakDay> _days = widget.records.recentDays(
    widget.gameDate,
    (_weeks - 1) * 7 + widget.gameDate.weekday % 7 + 1,
  );
  late StreakDay _selected = _days.last;
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _anim.value = 1 : _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _select(StreakDay day) {
    widget.fx.tap();
    setState(() => _selected = day);
  }

  static String _title(StreakDay d) => '${d.date.month}월 ${d.date.day}일 (${weekdayLabel(d.date)})';

  static String _detail(StreakDay d) => switch (d.kind) {
    StreakDayKind.played => d.score == 0 ? '${d.chosung} 참여했지만 0점이에요' : '${d.chosung} ${d.score}점',
    StreakDayKind.shield => '보호권으로 연속 기록을 지켰어요',
    StreakDayKind.pending => '아직 도전하지 않았어요',
    StreakDayKind.missed => '쉬어 간 날이에요',
  };

  Widget _cell(StreakDay day, double size) {
    final i = _days.indexOf(day);
    final start = 0.1 + (i ~/ 7) * 0.05 + (i % 7) * 0.02;
    final selected = identical(day, _selected);
    return Semantics(
      button: true,
      selected: selected,
      label: '${_title(day)}, ${_detail(day)}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(day),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Palette.ink : null,
            borderRadius: BorderRadius.circular(size * 0.28),
          ),
          child: ScaleTransition(
            scale: CurvedAnimation(
              parent: _anim,
              curve: Interval(start, start + 0.35, curve: Curves.easeOutBack),
            ),
            child: GrassCell(day: day, size: size - 5),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final played = _days.where((d) => d.kind == StreakDayKind.played).length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.records.currentStreak(widget.gameDate)}일 연속',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text('최근 $_weeks주 동안 $played일 참여했어요', style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, box) {
                        const labels = 24.0;
                        final size = ((box.maxWidth - labels) / _weeks).clamp(24.0, 48.0);
                        return Column(
                          children: [
                            for (var row = 0; row < 7; row++)
                              Row(
                                children: [
                                  SizedBox(
                                    width: labels,
                                    child: row.isOdd
                                        ? Text(
                                            weekdayLabel(_days[row].date),
                                            textScaler: TextScaler.noScaling,
                                            style: const TextStyle(fontSize: 13, color: Palette.inkSoft),
                                          )
                                        : null,
                                  ),
                                  for (var week = 0; week < _weeks; week++)
                                    if (week * 7 + row < _days.length)
                                      _cell(_days[week * 7 + row], size)
                                    else
                                      SizedBox.square(dimension: size),
                                ],
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    const _Legend(),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(color: Palette.card, borderRadius: BorderRadius.circular(16)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_title(_selected), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(_detail(_selected), style: const TextStyle(fontSize: 14, color: Palette.inkSoft)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('날짜는 오후 4시에 바뀌어요', style: TextStyle(fontSize: 12, color: Palette.inkSoft)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('닫기')),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(fontSize: 13, color: Palette.inkSoft)),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final (i, from) in StreakDay.levelFrom.indexed)
          item(
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: Palette.grass[i], borderRadius: BorderRadius.circular(5)),
            ),
            i == 0 ? '0점' : '$from점부터',
          ),
        item(const Icon(Icons.shield_rounded, size: 17, color: Palette.inkSoft), '보호권'),
      ],
    );
  }
}
