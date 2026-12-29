import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../core/leaderboard/leaderboard_service.dart';
import '../core/theme/app_theme.dart';
import '../game/daily_schedule.dart';
import '../widgets/chosung_tiles.dart';

/// 오늘의 랭킹. 점수는 Play 게임즈에서 불러오고 화면은 우리가 그린다.
/// 로그인과 밀린 점수 올리기는 openRanking이 먼저 끝낸다.
class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key});

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> with WidgetsBindingObserver {
  late final services = AppScope.of(context);
  Timer? _clock;
  DateTime _gameDate = DailySchedule.gameDate();
  DailyRanking? _ranking;
  bool _loading = true;
  int _loadId = 0;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 남은 시간을 갱신하고, 오후 4시가 지나면 새 랭킹을 불러온다.
  void _tick() {
    if (!mounted) return;
    final date = DailySchedule.gameDate();
    if (date == _gameDate) {
      setState(() {});
      return;
    }
    _gameDate = date;
    _ranking = null; // 어제 순위를 오늘 것처럼 보여주지 않는다
    _load();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() => _loading = true);
    final ranking = await services.leaderboard.loadDailyRanking();
    if (!mounted || id != _loadId) return; // 그사이 새로 부른 것이 있으면 버린다
    if (ranking == null && _ranking != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('새 순위를 불러오지 못했어요')));
    }
    setState(() {
      _ranking = ranking ?? _ranking;
      _loading = false;
    });
  }

  Future<void> _openPlayGames() async {
    final messenger = ScaffoldMessenger.of(context);
    if (await services.leaderboard.showDaily()) return;
    messenger.showSnackBar(const SnackBar(content: Text('Play 게임즈를 열지 못했어요. 잠시 후 다시 시도해 주세요')));
  }

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  /// 목록에 내가 없을 때 이유나 할 일을 알려 준다.
  String? _notice(DailyRanking ranking) {
    if (ranking.me != null) return null;
    final record = services.records.dailyFor(_gameDate);
    if (record == null) return '오늘의 초성에 도전하면 내 순위가 나와요';
    if (!services.records.isSubmitted(_gameDate)) return '내 점수를 아직 올리지 못했어요. 잠시 후 다시 열어 주세요';
    return '내 순위가 아직 안 보여요. Play 게임즈 프로필이 비공개면 순위에 나오지 않아요';
  }

  @override
  Widget build(BuildContext context) {
    final ranking = _ranking;
    final notice = ranking == null ? null : _notice(ranking);
    final me = ranking?.me;
    return Scaffold(
      appBar: AppBar(title: const Text('오늘의 랭킹')),
      body: RefreshIndicator(
        color: Palette.ink,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            _header(),
            const SizedBox(height: 20),
            if (ranking == null)
              _loading ? const _Loading() : _Failed(onRetry: _load)
            else ...[
              if (notice != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    notice,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, height: 1.5, color: Palette.inkSoft),
                  ),
                ),
              if (ranking.top.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text(
                    '아직 오늘 기록이 없어요',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                )
              else
                for (final entry in ranking.top)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RankRow(entry: entry),
                  ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 상위권 밖이면 내 순위를 아래에 고정해 보여준다
              if (me != null && !ranking!.top.any((e) => e.isMe)) ...[_RankRow(entry: me), const SizedBox(height: 10)],
              OutlinedButton(onPressed: _openPlayGames, child: const Text('Play 게임즈에서 전체 순위 보기')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    // 도전하기 전에는 여기서도 초성을 가린다
    final played = services.records.hasPlayed(_gameDate);
    final number = services.schedule.puzzleNumber(_gameDate);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Palette.card, borderRadius: BorderRadius.circular(24)),
      child: Row(
        children: [
          ChosungTiles(
            chosung: played ? services.schedule.chosungFor(_gameDate) : ChosungTiles.hidden,
            size: 48,
            dark: !played,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(DailySchedule.title(number), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  '초기화까지 ${_fmt(DailySchedule.untilNext())}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: Palette.inkSoft,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.entry});

  final RankEntry entry;

  @override
  Widget build(BuildContext context) {
    final fg = entry.isMe ? Colors.white : Palette.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: entry.isMe ? Palette.ink : Palette.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: Text(
              '${entry.rank}위',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: entry.rank <= 3 ? Palette.accent : fg),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              entry.isMe ? '${entry.name} (나)' : entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${entry.score}점',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: fg),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Center(child: CircularProgressIndicator(color: Palette.ink)),
  );
}

class _Failed extends StatelessWidget {
  const _Failed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        const Text('순위를 불러오지 못했어요', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('다시 시도')),
      ],
    ),
  );
}
