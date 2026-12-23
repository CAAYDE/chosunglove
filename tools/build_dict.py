"""앱에 내장할 사전(dict.json)을 만든다.

입력
  - data_raw/stdict_kr_korean.csv      표준국어대사전 표제어+품사 (korean-word-game/db, 2018-11 발췌)
  - data_raw/krdict_json_*/ *.json      한국어기초사전 전체 내려받기 (국립국어원, CC BY-SA 2.0 KR)
  - data_raw/nikl_2syllable.jsonl       표준국어대사전과 우리말샘의 2글자 단어 (tools/extract_nikl.py가 만든 것)
  - tools/extra_words.txt               사전에 없지만 인정하는 단어 (사용자 제보)
  - tools/everyday_words.txt            기초사전 등급은 없지만 누구나 아는 말 (요즘 말 등): 희귀 단어가 아니라 1점
  - tools/banned_words.txt              금칙어: 사전에서 완전히 제외
  - tools/hidden_words.txt              숨김 단어: 정답 인정, 놓친 단어 공개에서만 제외

출력
  - app/assets/data/dict.json
    {
      "v": 1,
      "words":  {"ㄱㅅ": ["가사", ...]},   # 정답 판정용 (2글자. 표준은 명사와 어근, 우리말샘은 명사, 기초사전은 대명사와 수사도)
      "common": {"ㄱㅅ": ["가수", ...]},   # 흔한 단어 1점, 나머지는 희귀 단어 2점 (기초사전, 등급 있음. "풍부하다"에 등급이 있으면 "풍부"도)
      "hidden": ["사정", ...]              # 놓친 단어로 보여주지 않을 단어
    }

실행: py -3 -I tools/build_dict.py
"""
import collections
import glob
import json
import os
import re
import sys

sys.stdout.reconfigure(encoding="utf-8")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STDICT = os.path.join(ROOT, "data_raw", "stdict_kr_korean.csv")
KRDICT_GLOB = os.path.join(ROOT, "data_raw", "krdict_json_*", "*.json")
NIKL = os.path.join(ROOT, "data_raw", "nikl_2syllable.jsonl")
EXTRA = os.path.join(ROOT, "tools", "extra_words.txt")
EVERYDAY = os.path.join(ROOT, "tools", "everyday_words.txt")
BANNED = os.path.join(ROOT, "tools", "banned_words.txt")
HIDDEN = os.path.join(ROOT, "tools", "hidden_words.txt")
OUT = os.path.join(ROOT, "app", "assets", "data", "dict.json")

CHOSEONG = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
WORD_RE = re.compile(r"[가-힣]{2}")  # MVP: 2글자 명사만
# 대명사와 수사, 의존 명사("너희", "다섯", "때문")는 명사가 아니라고 틀렸다고 하면 오류로 보여서 인정한다.
# 표준국어대사전에는 옛말과 방언이 섞여 있어, 이 품사들은 기초사전에 있는 것만 넣는다.
KRDICT_POS = {"명사", "대명사", "수사", "의존 명사"}
# 고유명사는 인정하지 않는다. 우리말샘의 "역사"는 대부분 외국 연호와 인물이라 함께 뺀다.
PROPER = {"인명", "책명", "고유명 일반"}  # 표준국어대사전의 지명은 몇 개뿐이고 예전 자료의 지명도 인정하므로 둔다 ("새재")
PROPER_OPEN = PROPER | {"지명", "역사"}
COMMON_LEVELS = {"초급", "중급", "고급"}


def choseong(word: str) -> str:
    return "".join(CHOSEONG[(ord(c) - 0xAC00) // 588] for c in word)


def load_list(path) -> set:
    banned = set()
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if line:
                banned.add(line)
    return banned


def load_stdict() -> set:
    words = set()
    with open(STDICT, encoding="utf-8-sig") as f:
        for line in f:
            line = line.strip()
            if "," not in line:
                continue
            word, pos = line.rsplit(",", 1)
            if pos == "명사" and WORD_RE.fullmatch(word):
                words.add(word)
    return words


def load_nikl():
    """(표준국어대사전 명사, 우리말샘 명사, 표준국어대사전 어근 {어근: 원래 말들}) 반환. 우리말샘은 방언, 북한어, 옛말을 뺀다."""
    std, opened, roots = set(), set(), {}
    with open(NIKL, encoding="utf-8") as f:
        for line in f:
            s = json.loads(line)
            if not WORD_RE.fullmatch(s["w"]):  # 뜻을 빌려 주는 말 (extract_nikl.py의 BORROWED)
                continue
            if s["s"] == "std" and "b" in s:
                roots.setdefault(s["w"], set()).add(s["b"][0])
            if s["p"] != "명사" or s["t"] != "일반어":
                continue
            if s["s"] == "std" and not PROPER & set(s["c"]):
                std.add(s["w"])
            elif s["s"] == "open" and not PROPER_OPEN & set(s["c"]):
                opened.add(s["w"])
    return std, opened, roots


def _feats(node) -> dict:
    f = node.get("feat", [])
    if isinstance(f, dict):
        f = [f]
    return {x["att"]: x["val"] for x in f}


def load_krdict():
    """(KRDICT_POS에 드는 모든 단어, 그중 등급 있는 단어, 품사와 글자 수에 상관없이 등급 있는 모든 말) 반환"""
    nouns, common, graded = set(), set(), set()
    files = sorted(glob.glob(KRDICT_GLOB))
    if not files:
        sys.exit(f"한국어기초사전 파일 없음: {KRDICT_GLOB}")
    for path in files:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for e in data["LexicalResource"]["Lexicon"]["LexicalEntry"]:
            fs = _feats(e)
            lemmas = e.get("Lemma", [])
            if isinstance(lemmas, dict):
                lemmas = [lemmas]
            if fs.get("vocabularyLevel") in COMMON_LEVELS:
                graded.update(_feats(lemma).get("writtenForm", "") for lemma in lemmas)
            if fs.get("lexicalUnit") != "단어" or fs.get("partOfSpeech") not in KRDICT_POS:
                continue
            for lemma in lemmas:  # 이형태가 있으면 Lemma가 여러 개
                word = _feats(lemma).get("writtenForm", "")
                if not WORD_RE.fullmatch(word):
                    continue
                nouns.add(word)
                if fs.get("vocabularyLevel") in COMMON_LEVELS:
                    common.add(word)
    return nouns, common, graded


def group(words) -> dict:
    g = collections.defaultdict(list)
    for w in sorted(words):
        g[choseong(w)].append(w)
    return dict(sorted(g.items()))


def main():
    banned = load_list(BANNED)
    hidden = load_list(HIDDEN)
    std = load_stdict()
    kr_all, kr_common, graded = load_krdict()
    nikl_std, nikl_open, root_bases = load_nikl()
    roots = set(root_bases)
    extra = load_list(EXTRA)

    before = std | kr_all
    valid = (before | nikl_std | nikl_open | roots | extra) - banned
    # 숨김 단어도 "흔한 단어"로는 취급 (맞혔을 때 희귀 단어로 잘못 표시되지 않게).
    # 놓친 단어 공개에서만 빠지도록 hidden 목록을 따로 내보낸다.
    # 쉬운 말의 어근("풍부하다"의 "풍부")도 흔한 단어다. 다만 단어로 보여주기엔 어색하고 일정표 기준도 바뀌므로
    # 놓친 단어에서는 뺀다.
    easy_roots = {w for w, bases in root_bases.items() if bases & graded} & valid - kr_common
    # 요즘 말도 같은 이유로 점수만 1점으로 한다.
    everyday = (load_list(EVERYDAY) | extra) & valid - kr_common
    common = kr_common & valid | easy_roots | everyday
    hidden_valid = sorted(hidden & valid | easy_roots | everyday)

    out = {"v": 1, "words": group(valid), "common": group(common), "hidden": hidden_valid}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))

    print(f"표준국어대사전 2글자 명사: {len(std):,}")
    print(f"기초사전 2글자 단어: {len(kr_all):,} (등급 있음 {len(kr_common):,})")
    print(f"기초사전에만 있는 단어: {len(kr_all - std):,}")
    print(f"새 표준국어대사전에서 추가: {len(nikl_std - before - banned):,}")
    print(f"우리말샘에서 추가: {len(nikl_open - nikl_std - before - banned):,}")
    print(f"어근에서 추가: {len(roots - nikl_std - nikl_open - before - banned):,}")
    print(f"금칙어로 제외: {len((before | nikl_std | nikl_open | roots) & banned):,} / 숨김(놓친 단어에서 제외): {len(hidden & valid):,} + 쉬운 어근 {len(easy_roots):,} + 요즘 말 {len(everyday):,}")
    print(f"최종 판정 단어: {len(valid):,} / 흔한 단어: {len(common):,}")
    print(f"출력: {OUT} ({os.path.getsize(OUT):,} bytes)")


if __name__ == "__main__":
    main()
