import 'dart:convert';

import 'package:flutter/services.dart';

import 'hangul.dart';

/// 단어 하나의 뜻과 그 출처.
class WordMeaning {
  const WordMeaning({required this.source, required this.senses});

  /// 자료의 한 줄: [출처 기호, 뜻, 뜻, ...]. 뜻이 두 곳에서 왔으면 기호가 두 개다 ('ks'). 'c'는 직접 쓴 뜻.
  factory WordMeaning.fromRow(List<String> row) {
    final marks = row.first.split('');
    final dictionaries = marks.map((c) => _dictionaries[c]).nonNulls.join(', ');
    return WordMeaning(
      source: [if (marks.contains('c')) '초성퀴즈', if (dictionaries.isNotEmpty) '국립국어원 $dictionaries'].join(', '),
      senses: row.sublist(1),
    );
  }

  static const _dictionaries = {'k': '한국어기초사전', 's': '표준국어대사전', 'o': '우리말샘'};

  /// '국립국어원 우리말샘'처럼 화면에 그대로 보여주는 이름.
  final String source;
  final List<String> senses;
}

/// 단어 뜻 (tools/build_meanings.py가 생성한 assets/data/meanings/).
///
/// 전체는 8MB가 넘어서 초성마다 파일을 나눴다. 단어를 누를 때 그 초성의 파일만 읽고, 마지막 것만 기억한다.
class WordMeanings {
  WordMeanings() : _preset = null;

  /// 테스트용.
  WordMeanings.fromMap(Map<String, List<String>> rows) : _preset = rows;

  final Map<String, List<String>>? _preset;
  String? _loadedChosung;
  Future<Map<String, List<String>>>? _loading;

  /// [chosung]에 속한 [word]의 뜻. 자료에 없거나 읽지 못하면 null.
  Future<WordMeaning?> of(String chosung, String word) async {
    try {
      final row = (_preset ?? await _load(chosung))[word];
      return row == null ? null : WordMeaning.fromRow(row);
    } catch (_) {
      _loadedChosung = null; // 다음에 다시 시도
      return null;
    }
  }

  Future<Map<String, List<String>>> _load(String chosung) {
    final running = _loading;
    if (running != null && _loadedChosung == chosung) return running;
    _loadedChosung = chosung;
    return _loading = rootBundle.loadString(assetFor(chosung), cache: false).then(parse);
  }

  /// 'ㄱㅅ' → 'assets/data/meanings/0_9.json'
  static String assetFor(String chosung) =>
      'assets/data/meanings/${chosung.split('').map(choseongList.indexOf).join('_')}.json';

  static Map<String, List<String>> parse(String raw) =>
      (jsonDecode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as List).cast<String>()));

  /// 우리말샘에서 [word]를 찾은 결과 페이지. 표준국어대사전 단어도 모두 들어 있다.
  static Uri dictionaryUrl(String word) => Uri.https('opendict.korean.go.kr', '/search/searchResult', {'query': word});
}
