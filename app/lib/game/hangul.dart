/// 한글 초성 유틸리티.
const List<String> choseongList = [
  'ㄱ', 'ㄲ', 'ㄴ', 'ㄷ', 'ㄸ', 'ㄹ', 'ㅁ', 'ㅂ', 'ㅃ', 'ㅅ', //
  'ㅆ', 'ㅇ', 'ㅈ', 'ㅉ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ',
];

const int _syllableStart = 0xAC00; // 가
const int _syllableEnd = 0xD7A3; // 힣

bool isSyllable(int rune) => rune >= _syllableStart && rune <= _syllableEnd;

/// 완성형 한글은 초성으로 바꾸고, 그 외 문자는 그대로 둔다.
String toChoseong(String text) => text.runes.map((r) {
  if (!isSyllable(r)) return String.fromCharCode(r);
  return choseongList[(r - _syllableStart) ~/ 588];
}).join();

/// 공백을 제거한 입력이 완성형 한글 [length]글자인지.
bool isHangulWord(String text, int length) {
  final runes = text.runes.toList();
  return runes.length == length && runes.every(isSyllable);
}

/// 입력 정규화: 모든 공백 제거.
String normalizeInput(String raw) => raw.replaceAll(RegExp(r'\s+'), '');
