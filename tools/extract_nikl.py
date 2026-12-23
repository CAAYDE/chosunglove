"""표준국어대사전과 우리말샘 XML 전체 자료에서 2글자 단어만 뽑아 작은 중간 파일로 만든다.

입력: data_raw/nikl_*/stdict/*.xml, data_raw/nikl_*/opendict/*.xml
      공식 사이트의 "내 정보 관리 > 사전 내려받기 > 전체 내려받기"(XML)와 같은 형식 (국립국어원, CC BY-SA 2.0 KR)
출력: data_raw/nikl_2syllable.jsonl   한 줄에 뜻 하나
      어근("다감")은 뜻이 "‘다감하다’의 어근."뿐이라, 표준국어대사전에 있는 원래 말의 뜻을 "b"에, 그 품사를 "bp"에 함께 담는다.
      원래 말은 동음이의어 번호까지 맞는 것만 쓴다 ("‘교첩하다02’의 어근"에 01의 뜻을 붙이지 않는다).
      tools/meaning_order.txt가 뜻을 빌려 오는 말("방 탈출")은 2글자가 아니어도 함께 뽑는다 (띄어쓰기는 뺀다).
      {"s": "std|open", "w": 단어, "p": 품사, "t": 일반어/방언/북한어/옛말, "u": 어휘/구..., "c": [전문 분야], "o": 원어, "d": 뜻}

실행: py -3 -I tools/extract_nikl.py   (자료 전체를 읽어 1~2분 걸린다)
"""
import glob
import json
import os
import re
import sys
from concurrent.futures import ProcessPoolExecutor
from xml.etree import ElementTree

sys.stdout.reconfigure(encoding="utf-8")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data_raw", "nikl_2syllable.jsonl")
WORD_RE = re.compile(r"[가-힣]{2}")
ROOT_RE = re.compile(r"‘([가-힣]+)(\d*)(?:「\d+」|\[\w+\])*’의 어근\.")
ORDER = os.path.join(ROOT, "tools", "meaning_order.txt")
BASE_RE = re.compile(r"[가-힣]{2}(하|거리|대|스럽|롭|이|없|되|지|쩍|맞|궂)다")


def borrowed():
    """meaning_order.txt의 "=말"에 적힌 말. 띄어 쓰는 말은 _로 적혀 있다."""
    with open(ORDER, encoding="utf-8") as f:
        lines = [line for line in f if not line.startswith("#")]
    return {m.replace("_", "") for line in lines for m in re.findall(r"\| *=(\S+)", line)}


BORROWED = borrowed()


def text(node, path):
    return (node.findtext(path) or "").strip()


def senses(item, source):
    info = item.find("word_info" if source == "std" else "wordInfo")
    word, number = re.fullmatch(r"(.*?)(\d*)", re.sub(r"[-^ㆍ]", "", text(info, "word"))).groups()  # "사슴01"
    if word.replace(" ", "") in BORROWED:
        word = word.replace(" ", "")
    is_base = source == "std" and BASE_RE.fullmatch(word)
    if not WORD_RE.fullmatch(word) and not is_base and word not in BORROWED:
        return
    base = {
        "s": source,
        "w": word,
        "n": number,
        "u": text(info, "word_unit"),
        "o": "".join(text(o, "original_language") for o in info.iter("original_language_info")),
    }
    if source == "std":
        pairs = [(text(p, "pos"), s) for p in info.iter("pos_info") for s in p.iter("sense_info")]
    else:
        pairs = [(text(s, "pos"), s) for s in item.iter("senseInfo")]
    for pos, sense in pairs:
        yield {
            **base,
            "p": pos,
            "t": text(sense, "type"),
            "c": [(c.text or "").strip() for c in sense.findall("cat_info/cat")],
            "d": re.sub(r"\s+", " ", text(sense, "definition")),
        }


def parse(path):
    source = "std" if os.path.basename(os.path.dirname(path)) == "stdict" else "open"
    out = []
    for _, node in ElementTree.iterparse(path):
        if node.tag == "item":
            out += senses(node, source)
            node.clear()
    return out


def main():
    files = sorted(glob.glob(os.path.join(ROOT, "data_raw", "nikl_*", "*dict", "*.xml")))
    if not files:
        sys.exit("XML 자료 없음: data_raw/nikl_*/stdict, opendict")
    rows, bases = [], {}
    with ProcessPoolExecutor(max_workers=4) as pool:
        for part in pool.map(parse, files):
            for s in part:
                key = (s["w"], s.pop("n"))
                if len(s["w"]) == 2 or s["w"] in BORROWED:
                    rows.append(s)
                else:
                    bases.setdefault(key, []).append(s)
    by_word = {}  # 번호와 상관없이 글자가 같은 원래 말
    for (word, _), defs in sorted(bases.items()):
        by_word.setdefault(word, []).append(defs)
    roots = no_base = 0
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        for s in rows:
            if m := ROOT_RE.fullmatch(s["d"]):
                roots += 1
                found = bases.get(m.groups(), [])
                if not found:  # 번호 없이 가리킨다. 어근이면 동사보다 형용사다 ("가공하다"는 두렵다)
                    same = [b for defs in by_word.get(m.group(1), []) for b in defs]
                    found = [b for b in same if b["p"] == "형용사"] or same
                s["b"] = [m.group(1), *(b["d"] for b in found)]
                s["bp"] = sorted({b["p"] for b in found})
                no_base += len(s["b"]) == 1
            f.write(json.dumps(s, ensure_ascii=False) + "\n")
    total = len(rows)
    print(f"어근 {roots:,}개 (원래 말의 뜻을 못 찾은 것 {no_base}개)")
    print(f"파일 {len(files)}개, 2글자 단어의 뜻 {total:,}개 -> {OUT} ({os.path.getsize(OUT):,} bytes)")


if __name__ == "__main__":
    main()
