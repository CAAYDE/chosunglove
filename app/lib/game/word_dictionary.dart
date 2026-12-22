import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 앱에 내장된 사전 (tools/build_dict.py가 생성한 assets/data/dict.json).
///
/// - [isValid]: 정답 판정 (표준국어대사전 명사와 어근 + 우리말샘 명사 + 한국어기초사전 명사, 대명사, 수사)
/// - [commonFor]: 흔한 단어 (한국어기초사전 등급 단어와 그 어근, 널리 쓰는 요즘 말) — 놓친 단어 공개, 희귀 단어 판정에 사용
class WordDictionary {
  WordDictionary._(this._words, this._common, this._hidden);

  final Map<String, Set<String>> _words;
  final Map<String, Set<String>> _common;

  /// 흔한 단어지만 "놓친 단어"로 먼저 보여주기엔 어색한 단어 (tools/hidden_words.txt와 "풍부" 같은 어근, 요즘 말).
  final Set<String> _hidden;

  static Future<WordDictionary> load() async {
    final raw = await rootBundle.loadString('assets/data/dict.json');
    return compute(parse, raw);
  }

  /// 테스트에서도 쓰기 위해 공개.
  static WordDictionary parse(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    Map<String, Set<String>> group(String key) =>
        (json[key] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as List).cast<String>().toSet()));
    final hidden = ((json['hidden'] as List?) ?? const []).cast<String>().toSet();
    return WordDictionary._(group('words'), group('common'), hidden);
  }

  bool isValid(String chosung, String word) => _words[chosung]?.contains(word) ?? false;

  /// 흔한 단어인지 (아니면 희귀 단어로 표시).
  bool isCommon(String chosung, String word) => _common[chosung]?.contains(word) ?? false;

  /// 희귀 단어 점수. 흔한 단어는 1점.
  static const rarePoints = 2;

  int pointsFor(String chosung, String word) => isCommon(chosung, word) ? 1 : rarePoints;

  int scoreOf(String chosung, Iterable<String> words) => words.fold(0, (sum, w) => sum + pointsFor(chosung, w));

  Set<String> commonFor(String chosung) => _common[chosung] ?? const {};

  /// 결과 화면의 "놓친 흔한 단어" 후보 (숨김 단어 제외).
  Set<String> missableFor(String chosung) => commonFor(chosung).difference(_hidden);

  int totalFor(String chosung) => _words[chosung]?.length ?? 0;
}
