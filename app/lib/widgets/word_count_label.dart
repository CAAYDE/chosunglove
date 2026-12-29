/// 찾은 단어 수 안내. 결과 화면과 공유 이미지가 같은 문구를 쓴다.
/// 예: "일반 단어 16개 + 희귀 단어 7개". 한쪽이 없으면 있는 쪽만 보여준다.
String wordCountLabel({required int total, required int rare}) =>
    [if (total > rare) '일반 단어 ${total - rare}개', if (rare > 0) '희귀 단어 $rare개'].join(' + ');
