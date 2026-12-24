import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/report/word_report_gate.dart';
import 'hangul.dart';

/// 사전에 없는 단어 제보.
///
/// 누르는 순간 기기에 저장하고 보낸다. 못 보낸 것은 남겨 두었다가 앱을 켤 때와 판이 끝날 때 다시 보낸다.
/// 그래서 화면은 인터넷 연결과 상관없이 바로 "제보했어요"로 바뀐다. 같은 단어는 한 기기에서 한 번만 보낸다.
class WordReporter extends ChangeNotifier {
  WordReporter(this._prefs, {required this.gate, required this.appVersion, Random? random})
    : _random = random ?? Random.secure() {
    _reported.addAll(_prefs.getStringList(_reportedKey) ?? const []);
    for (final raw in _prefs.getStringList(_pendingKey) ?? const <String>[]) {
      final item = _Pending.tryParse(raw);
      if (item != null) _pending.add(item);
    }
  }

  static const _reportedKey = 'word_report_words';
  static const _pendingKey = 'word_report_pending';

  /// 기기에 남겨 두는 최대 개수. 넘으면 오래된 것부터 지운다.
  static const maxReported = 500;
  static const maxPending = 50;

  /// 서버가 이만큼 거절하면 그만 보낸다 (앱을 켤 때마다 한 번씩만 센다).
  static const maxRefusals = 5;

  final SharedPreferences _prefs;
  final WordReportGate gate;
  final Future<String> Function() appVersion;
  final Random _random;

  final List<String> _reported = [];
  final List<_Pending> _pending = [];
  final Set<String> _refusedNow = {};
  Future<void>? _flushing;

  bool get enabled => gate.enabled;

  bool isReported(String word) => _reported.contains(word);

  @visibleForTesting
  int get pendingCount => _pending.length;

  /// 2글자 한글 단어를 제보한다. 이미 제보한 단어면 아무 일도 하지 않는다.
  Future<void> report(String word) async {
    if (!enabled || !isHangulWord(word, 2) || isReported(word)) return;
    _reported.add(word);
    if (_reported.length > maxReported) _reported.removeRange(0, _reported.length - maxReported);
    notifyListeners();

    var version = '';
    try {
      version = await appVersion();
    } catch (_) {
      // 버전을 몰라도 단어는 보낸다
    }
    _pending.add(_Pending(id: '${word}_${_suffix()}', word: word, version: version));
    if (_pending.length > maxPending) _pending.removeRange(0, _pending.length - maxPending);
    // 보낼 것을 먼저 저장한다. 사이에 앱이 꺼져도 "제보했어요"만 남고 단어가 사라지는 일이 없게
    await _savePending();
    await _prefs.setStringList(_reportedKey, List.of(_reported));
    await flush();
  }

  /// 못 보낸 제보를 보낸다. 이미 보내는 중이면 그것이 끝나기를 기다린다.
  Future<void> flush() {
    if (!enabled) return Future.value();
    return _flushing ??= _send().whenComplete(() => _flushing = null);
  }

  Future<void> _send() async {
    while (true) {
      // 보내는 사이에 새 제보가 들어올 수 있어서 매번 목록에서 다시 고른다
      final item = _pending.where((p) => !_refusedNow.contains(p.id)).firstOrNull;
      if (item == null) return;
      final result = await gate.send(
        WordReport(id: item.id, word: item.word, chosung: toChoseong(item.word), appVersion: item.version),
      );
      switch (result) {
        case WordReportResult.sent:
          _pending.remove(item);
        case WordReportResult.refused:
          _refusedNow.add(item.id);
          item.refusals++;
          if (item.refusals >= maxRefusals) _pending.remove(item);
        case WordReportResult.retryLater:
          return; // 연결이 안 되면 나머지도 마찬가지다
      }
      await _savePending();
    }
  }

  Future<void> _savePending() => _prefs.setStringList(_pendingKey, [for (final p in _pending) p.encode()]);

  String _suffix() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return [for (var i = 0; i < 8; i++) chars[_random.nextInt(chars.length)]].join();
  }
}

class _Pending {
  _Pending({required this.id, required this.word, required this.version, this.refusals = 0});

  final String id;
  final String word;
  final String version;
  int refusals;

  String encode() => jsonEncode({'id': id, 'w': word, 'v': version, 'n': refusals});

  static _Pending? tryParse(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return _Pending(
        id: json['id'] as String,
        word: json['w'] as String,
        version: json['v'] as String,
        refusals: json['n'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}
