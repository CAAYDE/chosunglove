"""앱에 내장할 사전(dict.json)을 만든다.

입력
  - data_raw/stdict_kr_korean.csv      표준국어대사전 표제어+품사 (korean-word-game/db, 2018-11 발췌)
  - data_raw/krdict_json_*/ *.json      한국어기초사전 전체 내려받기 (국립국어원, CC BY-SA 2.0 KR)
  - tools/banned_words.txt              금칙어: 사전에서 완전히 제외
  - tools/hidden_words.txt              숨김 단어: 정답 인정, 놓친 단어 공개에서만 제외

출력
  - app/assets/data/dict.json
    {
      "v": 1,
      "words":  {"ㄱㅅ": ["가사", ...]},   # 정답 판정용 (표준 + 기초사전 명사, 2글자)
      "common": {"ㄱㅅ": ["가수", ...]},   # 흔한 단어 (기초사전 명사, 등급 있음)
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
BANNED = os.path.join(ROOT, "tools", "banned_words.txt")
HIDDEN = os.path.join(ROOT, "tools", "hidden_words.txt")
OUT = os.path.join(ROOT, "app", "assets", "data", "dict.json")

CHOSEONG = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
WORD_RE = re.compile(r"[가-힣]{2}")  # MVP: 2글자 명사만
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


def _feats(node) -> dict:
    f = node.get("feat", [])
    if isinstance(f, dict):
        f = [f]
    return {x["att"]: x["val"] for x in f}


def load_krdict():
    """(모든 명사, 등급 있는 명사) 반환"""
    nouns, common = set(), set()
    files = sorted(glob.glob(KRDICT_GLOB))
    if not files:
        sys.exit(f"한국어기초사전 파일 없음: {KRDICT_GLOB}")
    for path in files:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for e in data["LexicalResource"]["Lexicon"]["LexicalEntry"]:
            fs = _feats(e)
            if fs.get("lexicalUnit") != "단어" or fs.get("partOfSpeech") != "명사":
                continue
            lemmas = e.get("Lemma", [])
            if isinstance(lemmas, dict):
                lemmas = [lemmas]
            for lemma in lemmas:  # 이형태가 있으면 Lemma가 여러 개
                word = _feats(lemma).get("writtenForm", "")
                if not WORD_RE.fullmatch(word):
                    continue
                nouns.add(word)
                if fs.get("vocabularyLevel") in COMMON_LEVELS:
                    common.add(word)
    return nouns, common


def group(words) -> dict:
    g = collections.defaultdict(list)
    for w in sorted(words):
        g[choseong(w)].append(w)
    return dict(sorted(g.items()))


def main():
    banned = load_list(BANNED)
    hidden = load_list(HIDDEN)
    std = load_stdict()
    kr_all, kr_common = load_krdict()

    valid = (std | kr_all) - banned
    # 숨김 단어도 "흔한 단어"로는 취급 (맞혔을 때 희귀 단어로 잘못 표시되지 않게).
    # 놓친 단어 공개에서만 빠지도록 hidden 목록을 따로 내보낸다.
    common = kr_common & valid
    hidden_valid = sorted(hidden & valid)

    out = {"v": 1, "words": group(valid), "common": group(common), "hidden": hidden_valid}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))

    print(f"표준국어대사전 2글자 명사: {len(std):,}")
    print(f"기초사전 2글자 명사: {len(kr_all):,} (등급 있음 {len(kr_common):,})")
    print(f"기초사전에만 있는 단어: {len(kr_all - std):,}")
    print(f"금칙어로 제외: {len((std | kr_all) & banned):,} / 숨김(놓친 단어에서 제외): {len(hidden_valid):,}")
    print(f"최종 판정 단어: {len(valid):,} / 흔한 단어: {len(common):,}")
    print(f"출력: {OUT} ({os.path.getsize(OUT):,} bytes)")


if __name__ == "__main__":
    main()
