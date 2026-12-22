"""단어 뜻 자료(app/assets/data/meanings/*.json)를 만든다. extract_nikl.py와 build_dict.py를 먼저 실행할 것.

입력: data_raw/krdict_json_*/*.json (한국어기초사전), data_raw/nikl_2syllable.jsonl (표준국어대사전, 우리말샘)
      모두 국립국어원, CC BY-SA 2.0 KR
출력: 초성마다 파일 하나. 이름은 초성 번호 두 개 (ㄱㅅ -> 0_9.json). 앱은 그 판의 초성 파일만 읽는다.
      {"가사": ["k", "음악에 붙여 부르는 말.", ...], ...}   첫 칸은 출처: k 기초사전, s 표준국어대사전, o 우리말샘

- 쉬운 말로 풀이한 기초사전이 먼저, 없으면 표준국어대사전, 그다음 우리말샘.
  다만 표준국어대사전에 지명 같은 고유명사 뜻만 있고 우리말샘에 일반 뜻이 있으면 우리말샘 ("인강").
- 기초사전에 뜻이 여러 개면 쉬운 등급(초급 > 중급 > 고급 > 없음)의 표제어부터.
- 앱 용량 때문에 표준국어대사전과 우리말샘은 뜻 MAX_SENSES개까지, 긴 풀이는 첫 문장만.

실행: py -3 -I tools/build_meanings.py
"""
import collections
import glob
import html
import json
import os
import re
import sys

sys.stdout.reconfigure(encoding="utf-8")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KRDICT_GLOB = os.path.join(ROOT, "data_raw", "krdict_json_*", "*.json")
NIKL = os.path.join(ROOT, "data_raw", "nikl_2syllable.jsonl")
DICT = os.path.join(ROOT, "app", "assets", "data", "dict.json")
OUT_DIR = os.path.join(ROOT, "app", "assets", "data", "meanings")

CHOSEONG = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"  # hangul.dart와 같은 순서
KRDICT_POS = {"명사", "대명사", "수사", "의존 명사"}  # build_dict.py와 같게
LEVEL_ORDER = {"초급": 0, "중급": 1, "고급": 2}
PROPER = {"지명", "인명", "책명", "고유명 일반", "역사"}
MAX_SENSES = 4
LONG = 90


def as_list(x):
    return [x] if isinstance(x, dict) else (x or [])


def feats(node):
    return {x["att"]: x["val"] for x in as_list(node.get("feat"))}


def clean(d):
    """사전 내부 표시를 걷어낸다: 태그, 다른 단어를 가리키는 번호(그놈01「1」), 화살표."""
    d = html.unescape(d).split("<DR")[0]  # 뒤에 붙는 표기 참고는 화면에 안 나오는 옛 글자가 많아 뺀다
    d = re.sub(r"<(sp_no|sense_no|each_sense_no)>.*?</\1>", "", d)
    d = re.sub(r"</?(?:[A-Z]{2}|equ|sub|sup|[IiBbl])(?: style=[^>]*)?>", "", d)
    d = re.sub(r"(?<=[가-힣])\d{2,3}(?!\d)|\[[ⅠⅡⅢⅣⅤ]+\]|「\d+」", "", d)
    d = re.sub(r"^→ ?(.+?)\.?$", r"‘\1’ 참고.", d)
    d = d.replace("⇒", "")
    return re.sub(r"\s+", " ", d).strip()


def shorten(d):
    if len(d) <= LONG:
        return d
    first = re.match(r".+?다\.(?= )|.+?[가-힣]\.(?= )", d)
    return first.group(0) if first else d


def load_krdict(valid):
    files = sorted(glob.glob(KRDICT_GLOB))
    if not files:
        sys.exit(f"한국어기초사전 파일 없음: {KRDICT_GLOB}")
    found = collections.defaultdict(list)  # 단어 -> [(등급 순서, 동음이의어 번호, 뜻 목록)]
    for path in files:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for e in data["LexicalResource"]["Lexicon"]["LexicalEntry"]:
            fs = feats(e)
            if fs.get("lexicalUnit") != "단어" or fs.get("partOfSpeech") not in KRDICT_POS:
                continue
            senses = [s for s in (clean(feats(s).get("definition", "")) for s in as_list(e.get("Sense"))) if s]
            if not senses:
                continue
            key = (LEVEL_ORDER.get(fs.get("vocabularyLevel"), 3), int(fs.get("homonym_number") or 0))
            for word in {feats(l).get("writtenForm", "") for l in as_list(e.get("Lemma"))} & valid:
                found[word].append((*key, senses))
    return {w: [s for _, _, senses in sorted(v) for s in senses] for w, v in found.items()}


def load_nikl(valid):
    """{단어: (출처, 뜻 목록)}. 일반어 명사가 먼저고, 고유명사와 방언 등은 그것밖에 없을 때만 쓴다."""
    found = collections.defaultdict(list)
    roots = collections.defaultdict(list)
    everyday = set()  # 표준국어대사전이나 우리말샘에 전문어가 아닌 명사 뜻이 있는 단어
    with open(NIKL, encoding="utf-8") as f:
        for n, line in enumerate(f):
            s = json.loads(line)
            if s["w"] not in valid or not s["d"]:
                continue
            if s["s"] == "std" and "b" in s:  # 어근: 원래 말의 뜻을 보여준다
                base, *defs = s["b"]
                roots[s["w"]] += [f"‘{base}’의 어근. {shorten(clean(d))}".strip() for d in defs or [""]]
                continue
            if "명사" not in s["p"]:
                continue
            if re.search("[\ue000-\uf8ff]|<img|좆|좃", html.unescape(s["d"]).split("<DR")[0]):
                # 폰트에 없는 옛 글자, 수식 그림, 비속어가 들어간 풀이
                continue
            rank = (s["t"] != "일반어") * 2 + bool(PROPER & set(s["c"]))
            if rank == 0 and (s["s"] == "std" or not s["c"]):
                everyday.add(s["w"])
            found[s["w"]].append((rank, s["s"] == "open", n, shorten(clean(s["d"]))))
    out = {}
    for w, senses in found.items():
        senses.sort()
        best = senses[0][:2]
        out[w] = ("o" if best[1] else "s", [s[3] for s in senses if s[:2] == best])
    # 어근은 다른 뜻이 없거나 우리말샘의 전문어뿐일 때 쓴다 ("두근"이 머리 근육으로만 나오지 않게)
    for w, senses in roots.items():
        if w not in everyday:
            out[w] = ("s", senses)
    return out


def main():
    with open(DICT, encoding="utf-8") as f:
        groups = json.load(f)["words"]
    valid = {w for words in groups.values() for w in words}
    nikl = load_nikl(valid)
    krdict = load_krdict(valid)

    os.makedirs(OUT_DIR, exist_ok=True)
    for old in glob.glob(os.path.join(OUT_DIR, "*.json")):
        os.remove(old)
    count, size, missing = collections.Counter(), 0, []
    for chosung, words in groups.items():
        out = {}
        for w in words:
            if w in krdict:
                tag, senses = "k", krdict[w]
            elif w in nikl:
                tag, senses = nikl[w]
            else:
                missing.append(w)
                continue
            unique = list(dict.fromkeys(senses))
            out[w] = [tag, *(unique if tag == "k" else unique[:MAX_SENSES])]
            count[tag] += 1
        path = os.path.join(OUT_DIR, "_".join(str(CHOSEONG.index(c)) for c in chosung) + ".json")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        size += os.path.getsize(path)
    print(f"뜻이 있는 단어: {sum(count.values()):,} / {len(valid):,}  출처별 {dict(count)}")
    print(f"뜻이 없는 단어 {len(missing)}개: {' '.join(missing[:60])}")
    print(f"파일 {len(groups)}개, 합계 {size:,} bytes")


if __name__ == "__main__":
    main()
