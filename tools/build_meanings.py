"""단어 뜻 자료(app/assets/data/meanings/*.json)를 만든다. extract_nikl.py와 build_dict.py를 먼저 실행할 것.

입력: data_raw/krdict_json_*/*.json (한국어기초사전), data_raw/nikl_2syllable.jsonl (표준국어대사전, 우리말샘)
      모두 국립국어원, CC BY-SA 2.0 KR
출력: 초성마다 파일 하나. 이름은 초성 번호 두 개 (ㄱㅅ -> 0_9.json). 앱은 그 판의 초성 파일만 읽는다.
      {"가사": ["k", "음악에 붙여 부르는 말.", ...], ...}   첫 칸은 출처: k 기초사전, s 표준국어대사전, o 우리말샘 (섞이면 "ks"),
      c 직접 쓴 뜻

뜻을 고르는 순서
1. 기초사전의 명사 뜻. 여러 개면 쉬운 등급(초급 > 중급 > 고급 > 없음)의 표제어부터.
2. 기초사전에 다른 꼴로 있는 말: 어근("위대" -> ‘위대하다’)과 부사, 동사 등("다시")을 쉬운 등급부터,
   그다음 표준어만 가리키는 말("애기 -> 아기", 그 뜻을 붙인다). 그 뒤에 3의 명사 뜻을 붙인다.
3. 표준국어대사전, 없으면 우리말샘. 명사 뜻 뒤에 어근과 부사 뜻을 붙인다.
   고유명사, 방언, 작품 이름은 다른 명사 뜻이 없을 때만 쓰고 어근과 부사 뜻 뒤에 놓는다 ("인강").
4. 그래도 드문 뜻이 먼저 나오거나 흔한 뜻이 없는 단어는 tools/meaning_order.txt에서 정한다.
5. 흔한 뜻이 어느 자료에도 없는 단어는 tools/own_meanings.txt에 직접 쓴 뜻을 맨 앞에 놓는다.
앱 용량 때문에 2부터는 뜻 MAX_SENSES개까지, 표준국어대사전과 우리말샘의 긴 풀이는 첫 문장만 쓴다.
표현만 다른 같은 뜻("흘겨보는 모양", "흘겨보다")은 한 번만 쓴다. 한 사전이 나누어 놓은 뜻은 비슷해도 둘 다 쓴다.

실행: py -3 -I tools/build_meanings.py
"""
import collections
import difflib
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
ORDER = os.path.join(ROOT, "tools", "meaning_order.txt")
OWN = os.path.join(ROOT, "tools", "own_meanings.txt")
OUT_DIR = os.path.join(ROOT, "app", "assets", "data", "meanings")

CHOSEONG = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"  # hangul.dart와 같은 순서
KRDICT_POS = {"명사", "대명사", "수사", "의존 명사"}  # build_dict.py와 같게
OTHER_POS = {"부사", "동사", "형용사", "관형사", "감탄사", "품사 없음"}
LEVEL_ORDER = {"초급": 0, "중급": 1, "고급": 2}
PROPER = {"지명", "인명", "책명", "고유명 일반", "역사"}
MAX_SENSES = 4
LONG = 90
SUPERSCRIPT = str.maketrans("0123456789-－+hn", "⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁻⁺ʰⁿ")
SUBSCRIPT = str.maketrans("0123456789n+", "₀₁₂₃₄₅₆₇₈₉ₙ₊")
NORM = re.compile(r"규범 표기는 ‘([^’]+)’이다\.$")
TITLE = re.compile(r"대중가요|(감독|주연|제작)[^.]*영화|(태풍|허리케인)의 이름|(지은|쓴|발표한)[^.]*(소설|시집|희곡|동화)")
# 원본의 오타와, 흔한 성씨가 빠져 있어 본관 설명이 틀리게 읽히는 풀이
CORRECTIONS = {
    "째즈": (r"(?<!1)9세기 말", "19세기 말"),
    "폴대": ("바치거나", "받치거나"),
    "자삭": ("삭제’을", "삭제’를"),
    "연준": ("제도’을", "제도’를"),
    "빈간": ("부분. ‘빈칸’", "부분. 규범 표기는 ‘빈칸’"),
    "레기": ("<레기는", "레기는"),
    "잭팟": (r"^영화계.*?(?=성인 오락기)", ""),
    "케톤": (r" 일반식은.*", ""),
    "불퉁거리다": ("화을", "화를"),
    "영특하다": ("흘륭", "훌륭"),
    "진용": ("집단를", "집단을"),
    "론진": ("반대을", "반대를"),
    "노덕": ("승려을", "승려를"),
    "약궤": ("구멍를", "구멍을"),
    "몸판": ("옷깃와", "옷깃과"),
    "액괴": ("이르는말", "이르는 말"),
    "텅장": ("이르는말", "이르는 말"),
    "위젯": (" 규범 표기는 ‘위’이다.", ""),
    **{w: (r" (주요 )?본관은.*", "") for w in ("이씨", "서씨", "조씨", "우씨", "한씨", "진씨")},
}


def as_list(x):
    return [x] if isinstance(x, dict) else (x or [])


def feats(node):
    return {x["att"]: x["val"] for x in as_list(node.get("feat"))}


def with_josa(word, josa):
    """받침에 맞는 조사를 붙인다 (봄동, 로 -> 봄동으로)."""
    final = (ord(word[-1]) - 0xAC00) % 28
    for with_final, without in (("을", "를"), ("이", "가"), ("은", "는"), ("과", "와"), ("으로", "로")):
        if josa in (with_final, without):
            josa = with_final if final and not (without == "로" and final == 8) else without
            break
    return f"‘{word}’{josa}"


def clean(d, word):
    """사전 내부 표시를 걷어낸다: 태그, 다른 단어를 가리키는 번호(그놈01[1]「1」), 화살표.

    번호는 가리키는 말 뒤에 붙은 것만 지운다. 본문의 숫자("제32대 왕", "제16호 태풍")는 남겨야 한다.
    """
    d = html.unescape(d).split("<DR")[0]  # 뒤에 붙는 표기 참고는 화면에 안 나오는 옛 글자가 많아 뺀다
    d = d.replace("\uf85e", "·").replace("〓", "=")
    d = re.sub(r"<(\w+_no)>.*?</\1>", "", d)
    d = re.sub(r"<sup(?: [^>]*)?>(.*?)</sup>", lambda m: m[1].translate(SUPERSCRIPT), d)
    d = re.sub(r"<sub(?: [^>]*)?>(.*?)</sub>", lambda m: m[1].translate(SUBSCRIPT), d)
    d = re.sub(r"</?(?:[A-Z]{2}|equ|ptrn|[IiBbl])(?: style=[^>]*)?>", "", d)
    # ‘「1」’의 뿌리 -> ‘황기’의 뿌리 (같은 단어의 다른 뜻을 가리킨다)
    d = re.sub(r"‘(?:「\d+」|\[[ⅠⅡⅢⅣⅤ]\])’(을|를|으로|로|이|가|은|는|과|와)?(?![가-힣])", lambda m: with_josa(word, m[1] or ""), d)
    d = re.sub(r"‘(?:「\d+」|\[[ⅠⅡⅢⅣⅤ]\])’", f"‘{word}’", d)
    d = re.sub(r"(?<= )「\d+」(을|를|으로|로|이|가|은|는|과|와)", lambda m: with_josa(word, m[1]), d)  # "따위의 「1」이 닿는"
    d = re.sub(r"(?<=[가-힣])0\d(?!\d)", "", d)
    d = re.sub(r"(‘[^’]*[가-힣])(?<!제)[1-9]\d(?=[’「\[(])", r"\1", d)
    d = re.sub(r"(?<=[가-힣])\[\d\](?=[’「])|\[[ⅠⅡⅢⅣⅤ]+\]|「\d+」|(?<=[가-힣])_", "", d)
    d = re.sub(r"(?<=규범 표기는 ‘)[^’]+", lambda m: re.sub(r"[-^]", "", m[0]), d)
    d = d.replace("⇒", "")
    d = re.sub(r" ?규범 표기는 미확정이다\.", "", d)
    d = re.sub(r"(?<=\.) ?[=≒][가-힣]+(「\d+」)?\.$", "", d)  # "자유민. =시민."
    d = re.sub(r"(?:규범 표기는 ?)+‘?([가-힣 ]+)’? ?이다\.$", r"규범 표기는 ‘\1’이다.", d)
    if is_reference(d):  # "→ 어미 1.", "→ 전장21.", "→ 고깔 ‘고깔."
        d = re.sub(r"^→ ?([^‘]+?)(?: ?\d+)?(?: ‘.*)?\.?$", r"‘\1’ 참고.", d)
    d = re.sub(r"\s+", " ", d).strip()
    if word in CORRECTIONS:
        d = re.sub(*CORRECTIONS[word], d)
    return d


def is_reference(d):
    """뜻 없이 표준어만 가리키는 풀이."""
    return d.startswith("→")


def balanced(d):
    return all(d.count(a) == d.count(b) for a, b in ("()", "[]", "‘’", "“”", "≪≫", "<>"))


def shorten(d):
    """긴 풀이는 첫 문장만. 따옴표나 괄호 안에서는 끊지 않고, 맨 끝의 규범 표기 안내는 남긴다."""
    if len(d) <= LONG:
        return d
    for ending in (r"다\.(?= )", r"[가-힣]\.(?= )"):
        for m in re.finditer(ending, d):
            vague = m.end() <= 30 and re.search(r"(하나|한 가지|일종)\.$", d[: m.end()])  # "도박 기구의 하나."
            if balanced(d[: m.end()]) and not vague:
                norm = NORM.search(d, m.end())
                return d[: m.end()] + (f" {norm[0]}" if norm else "")
    return d


def showable(d):
    """폰트에 없는 옛 글자(사용자 정의 영역)나 수식 그림이 나오기 전까지의 온전한 문장들. 없으면 빈 글."""
    d = html.unescape(d).split("<DR")[0]
    bad = re.search("[\ue000-\uf85d\uf85f-\uf8ff]|<img|<span", d)
    if not bad:
        return d
    ends = [m.end() for m in re.finditer(r"다\.(?= )|[가-힣]\.(?= )", d[: bad.start()]) if balanced(d[: m.end()])]
    return d[: ends[-1]] if ends else ""


def read_nikl(valid):
    with open(NIKL, encoding="utf-8") as f:
        for line in f:
            s = json.loads(line)
            if s["w"] in valid and s["d"]:
                yield s


def load_krdict(valid):
    """(명사 뜻, 어근과 다른 품사의 뜻, 표준어 안내, 2글자가 아닌 말까지 모든 표제어의 뜻). 모두 {단어: 뜻 목록}."""
    files = sorted(glob.glob(KRDICT_GLOB))
    if not files:
        sys.exit(f"한국어기초사전 파일 없음: {KRDICT_GLOB}")
    entries = collections.defaultdict(list)  # 표제어 -> [(등급 순서, 동음이의어 번호, 품사, 뜻 목록)]
    for path in files:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for e in data["LexicalResource"]["Lexicon"]["LexicalEntry"]:
            fs = feats(e)
            defs = [d for d in (feats(s).get("definition", "") for s in as_list(e.get("Sense"))) if d]
            if not defs:
                continue
            level = LEVEL_ORDER.get(fs.get("vocabularyLevel"), 3)
            pos = fs.get("partOfSpeech") if fs.get("lexicalUnit") == "단어" else "구"
            for form in {feats(l).get("writtenForm", "") for l in as_list(e.get("Lemma"))}:
                entries[form].append((level, int(fs.get("homonym_number") or 0), pos, defs))

    def follow(d, word):
        """‘어미’ 참고. 자녀를 둔 여자를 이르는 말. (원본: "→ 어미 1") 그 말이 기초사전에 없으면 None."""
        m = re.fullmatch(r"→ ?(.+?)(?: ?(\d+))?\.?", html.unescape(d).strip())
        found = sorted(entries.get(m[1], []), key=lambda e: e[1])
        exact = [e for e in found if e[1] == int(m[2] or 0)] or found
        target = [t for *_, defs in exact for t in defs if not is_reference(t)]
        return f"{clean(d, word)} {clean(target[0], m[1])}" if target else None

    nouns, references = {}, {}
    others = collections.defaultdict(list)  # 단어 -> [(등급 순서, 부사와 동사 등인지, 뜻 목록)]
    for w in valid & entries.keys():
        found = sorted(entries[w])
        noun_defs = [d for _, _, pos, defs in found if pos in KRDICT_POS for d in defs]
        real = [clean(d, w) for d in noun_defs if not is_reference(d)]
        refs = [t for t in (follow(d, w) for d in noun_defs if is_reference(d)) if t]
        if real:
            nouns[w] = real + refs
            continue
        if refs:
            references[w] = refs
        for level, _, pos, defs in found:
            if pos in OTHER_POS and (real := [clean(d, w) for d in defs if not is_reference(d)]):
                others[w].append((level, 1, real))
    seen = set()
    for s in read_nikl(valid):
        w = s["w"]
        if "b" not in s or w in nouns or (w, s["b"][0]) in seen:
            continue
        base = s["b"][0]
        seen.add((w, base))
        for level, _, pos, defs in sorted(entries.get(base, [])):
            # 글자만 같은 동사는 뺀다 ("비약"은 비천하다는 ‘비약하다’의 어근이지, 논리를 건너뛴다는 말의 어근이 아니다)
            if pos in s["bp"] or not base.endswith("하다"):
                texts = [f"‘{base}’의 어근. {clean(d, base)}" for d in defs if not is_reference(d)]
                if texts:
                    others[w].append((level, 0, texts))
    others = {w: spread(sorted(groups, key=lambda g: g[:2])) for w, groups in others.items()}
    every = {w: [clean(d, w) for *_, defs in sorted(found) for d in defs if not is_reference(d)] for w, found in entries.items()}
    return nouns, others, references, every


def spread(groups):
    """어근과 부사가 모두 있으면 둘씩 먼저 보여준다: [(등급, 종류, 뜻 목록)] -> 뜻 목록."""
    kinds = {}
    for _, kind, texts in groups:
        kinds.setdefault(kind, []).extend(texts)
    size = 2 if len(kinds) > 1 else MAX_SENSES
    return [t for texts in kinds.values() for t in texts[:size]] + [t for texts in kinds.values() for t in texts[size:]]


def core(text):
    """뜻이 같은지 견줄 때 쓰는 알맹이: 어근 표시, 규범 표기, "모양", "소리"를 뗀다."""
    text = re.sub(r"^‘[^’]+’의 어근\. | ?규범 표기는.*| ?‘[^’]+’보다 [^.]*느낌을 준다\.", "", text)
    text = re.sub(r" ?또는 (그런? .{1,3}|그렇게 (되게 )?하다)\.$", "", text)
    text = re.sub(r"[^가-힣]", "", text.replace(" 따위", " 등"))
    return re.sub(r"(는|은|한)?(모양|소리|것|짓)(이나다|를내다)?$|(함|하다|하게|다|없음|없이|에|마다)$", "", text)


def same_meaning(a, b):
    """어근 풀이("흘겨보다.")와 부사나 명사 풀이("흘겨보는 모양.")처럼 표현만 다른 같은 내용인지."""
    a, b = core(a), core(b)
    if min(len(a), len(b)) < 3:
        return a == b
    same = sum(m.size for m in difflib.SequenceMatcher(None, a, b, False).get_matching_blocks() if m.size > 1)
    short, long = sorted((len(a), len(b)))
    return same >= 0.75 * long or (same >= 0.9 * short and short >= 0.6 * long)


def root_of(text):
    m = re.match("‘([^’]+)’의 어근\\.", text)
    return m and m[1]


def unlike(senses):
    """앞에 나온 것과 같은 내용을 뺀다. 한 사전 안의 명사끼리, 같은 말의 어근 뜻끼리는 다른 뜻이므로 견주지 않는다."""
    out = []
    for source, text in senses:
        rivals = [t for s, t in out if s != source or root_of(text) != root_of(t)]
        if not any(same_meaning(text, t) for t in rivals):
            out.append((source, text))
    return out


def load_nikl(valid):
    """(명사와 어근 뜻 {단어: [(출처, 뜻), ...]}, 부사 뜻 {단어: 뜻 목록}, 명사 뜻의 순위 {단어: 순위}, 전문어가 아닌 명사가 있는 단어).

    순위: 0 일반어, 1 고유명사와 역사 용어, 4 이상 방언과 작품 이름. 순위가 가장 앞선 뜻만 쓴다.
    """
    found = collections.defaultdict(list)
    roots = collections.defaultdict(list)
    references = collections.defaultdict(list)  # 뜻 없이 표준어만 가리키는 풀이 ("→ 해님"): [(고유명사인지, 표준어)]
    adverbs = collections.defaultdict(list)
    everyday = set()  # 표준국어대사전이나 우리말샘에 전문어가 아닌 명사 뜻이 있는 단어
    for n, s in enumerate(read_nikl(valid)):
        w, category = s["w"], [c for c in s["c"] if c and c != "없음"]
        if s["s"] == "std" and "b" in s:  # 어근: 원래 말의 뜻을 보여준다
            base, *defs = s["b"]
            roots[w] += [("s", f"‘{base}’의 어근. {shorten(clean(d, base))}".strip()) for d in defs or [""]]
            continue
        d = showable(s["d"])
        if (s["s"], s["p"], s["t"]) == ("std", "부사", "일반어") and d and not is_reference(d):
            adverbs[w].append(("s", shorten(clean(d, w))))
        if "명사" not in s["p"] or not d or re.search("(?<!놋)(좆|좃)", d):  # "놋좆"은 배의 부품이다
            continue
        proper = bool(PROPER & set(category))
        if is_reference(d):
            references[w].append((proper, re.match(r"‘(.+?)’ 참고\.", clean(d, w))[1]))
            continue
        text = shorten(clean(d, w))
        is_open = s["s"] == "open"
        if is_open and NORM.search(text) and re.search("성적 (행위|관계)", text):  # 표준어 안내만 남긴다
            continue
        title = bool(TITLE.search(text))  # 표준국어대사전의 "설국"은 남기고, 우리말샘의 영화와 노래는 뺀다
        rank = 6 if title and is_open else (s["t"] != "일반어") * 4 + proper
        if rank == 0 and not (is_open and category):
            everyday.add(w)
        # 우리말샘은 전문 분야가 없는 뜻부터 ("루키"가 영화보다 신인 선수로 먼저 나오게)
        found[w].append((rank, is_open, title or (is_open and bool(category)), n, text))

    nouns, ranks = {}, {}
    for w in found.keys() | references.keys():
        senses = sorted(found[w])
        best = senses[0][:2] if senses else (9, False)
        chosen = [("o" if s[1] else "s", s[4]) for s in senses if s[:2] == best]
        general = [target for proper, target in references[w] if not proper]
        targets = list(dict.fromkeys(general if general or best[0] < 4 else [t for _, t in references[w]]))
        if targets:
            # 우리말샘에는 "햇님"에도 뜻과 규범 표기가 함께 있다
            spelled = {m[1]: s[4] for s in reversed(senses) if s[1] and (m := NORM.search(s[4]))}
            guide = [("o", spelled[t]) if t in spelled else ("s", f"‘{t}’ 참고.") for t in targets]
            if best[0] >= 4:  # 방언보다는 표준어 안내가 낫다
                chosen = guide
            elif not best[1]:
                chosen = chosen + guide
            elif any(t in spelled for t in targets):
                chosen.sort(key=lambda s: not NORM.search(s[1]))
            else:
                chosen = chosen[: MAX_SENSES - 1] + guide
        nouns[w] = chosen
        ranks[w] = 0 if targets else best[0]
    # 어근은 표준국어대사전의 일반어 뒤, 고유명사 앞에 붙인다. 우리말샘의 전문어뿐이면 어근만 쓴다 ("두근"은 머리 근육이 아니다).
    for w, defs in roots.items():
        current = nouns.get(w, [])
        guided = any(re.search("참고|규범 표기", text) for _, text in current)
        if w not in everyday and not guided and not any(source == "s" for source, _ in current):
            current = [("s", s[4]) for s in sorted(found[w]) if not s[1] and s[0] < 4]  # 전문어에 밀린 역사 용어 ("가포")
            ranks[w] = 1 if current else 0
            if not current:
                nouns[w] = defs
        if any(source == "s" for source, _ in current) or guided:
            nouns[w] = unlike(defs + current if ranks[w] else current + defs)
    return nouns, adverbs, ranks, everyday


def load_table(path, valid):
    """meaning_order.txt와 own_meanings.txt: {단어: [칸, ...]}"""
    name = os.path.basename(path)
    order = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.strip() and not line.startswith("#"):
                word, *parts = (p.strip() for p in line.split("|"))
                if word not in valid:
                    sys.exit(f"{name}: 정답에 없는 단어 {word}")
                if word in order:
                    sys.exit(f"{name}: 두 번 나온 단어 {word}")
                order[word] = parts
    return order


def main():
    with open(DICT, encoding="utf-8") as f:
        groups = json.load(f)["words"]
    valid = {w for words in groups.values() for w in words}
    nouns, others, references, krdict = load_krdict(valid)
    nikl, adverbs, ranks, everyday = load_nikl(valid)

    def choose(w):
        noun, other, reference = ([("k", text) for text in part.get(w, [])] for part in (nouns, others, references))
        more = nikl.get(w, [])
        if noun:
            return noun
        if not (other or reference):
            names = [m for m in more if ranks.get(w) and not root_of(m[1])]  # 고유명사, 방언, 작품 이름
            plain = [m for m in more if m not in names]
            adverb = adverbs.get(w, [])
            if adverb and ranks.get(w, 0) >= 4:
                names = []
            first, second = (plain, adverb) if w in everyday else (adverb, plain)
            second = [s for s in second if not any(same_meaning(s[1], t) for _, t in first)]
            return unlike(first + second + names)
        shown = {root_of(text) for _, text in other}
        more = [m for m in more if root_of(m[1]) not in shown if root_of(m[1])] + [
            m for m in more if not root_of(m[1]) and not ranks.get(w)
        ]
        if reference:
            more = [m for m in more if m[0] == "s" and "참고." not in m[1]]
            return unlike(other[:2] + reference + more)
        size = MAX_SENSES - 1 if more else MAX_SENSES
        return unlike(other[:size] + more + other[size:])

    chosen = {w: choose(w) for w in valid}
    order = load_table(ORDER, valid)
    borrowed = {part[1:].split(" ")[0].replace("_", "") for parts in order.values() for part in parts if part[0] == "="}
    pool = collections.defaultdict(list)
    for s in read_nikl(order.keys() | borrowed):
        for base_def in s.get("b", [])[1:]:
            pool[s["w"]].append(("s", f"‘{s['b'][0]}’의 어근. {shorten(clean(base_def, s['b'][0]))}"))
        if (text := showable(s["d"])) and "b" not in s:
            pool[s["w"]].append(("o" if s["s"] == "open" else "s", shorten(clean(text, s["w"]))))
    problems = []
    for w, parts in order.items():
        first = []
        for part in parts:
            if part.startswith("-"):
                chosen[w] = [s for s in chosen[w] if part[1:] not in s[1]]
                continue
            if part.startswith("="):
                standard, _, key = part[1:].partition(" ")
                plain, standard = standard.replace("_", ""), standard.replace("_", " ")
                senses = [("k", t) for t in krdict.get(standard, krdict.get(plain, []))] + pool[plain]
                match = next((s for s in senses if key in s[1]), None)
                if not match:
                    problems.append(f"{w}에서 빌려 올 ‘{part}’를 찾지 못함: {[text for _, text in senses]}")
                    continue
                source, text = match
                first.append((source, f"‘{standard}’ 참고. {text}"))
                chosen[w] = [s for s in chosen[w] if not re.match("‘.+?’ 참고", s[1])]
                continue
            match = next((s for s in chosen[w] + sorted(pool[w], key=lambda s: s[0] == "o") if part in s[1]), None)
            if not match:
                problems.append(f"{w}에서 ‘{part}’가 든 뜻을 찾지 못함: {[text for _, text in pool[w]]}")
                continue
            first.append(match)
        chosen[w] = unlike(first + [s for s in chosen[w] if s not in first])
    if problems:
        sys.exit("meaning_order.txt\n" + "\n".join(problems))
    own = load_table(OWN, valid)
    for w, parts in own.items():
        drop = [p[1:] for p in parts if p.startswith("-")]
        if missing := [d for d in drop if not any(d in text for _, text in chosen[w])]:
            sys.exit(f"own_meanings.txt: {w}에서 뺄 뜻 {missing}을 찾지 못함")
        rest = [s for s in chosen[w][:MAX_SENSES] if not any(d in s[1] for d in drop)]
        chosen[w] = unlike([("c", p) for p in parts if not p.startswith("-")] + rest)

    os.makedirs(OUT_DIR, exist_ok=True)
    for old in glob.glob(os.path.join(OUT_DIR, "*.json")):
        os.remove(old)
    count, size, missing = collections.Counter(), 0, []
    for chosung, words in groups.items():
        out = {}
        for w in words:
            unique = {}
            for source, text in chosen[w]:
                if not any(other.startswith(f"{text} ") for _, other in chosen[w]):  # "이른 가을."과 "이른 가을. 주로 음력…"
                    unique.setdefault(text, source)
            unique = list(unique.items())
            if w not in nouns and w not in own:
                unique = unique[:MAX_SENSES]
            if not unique:
                missing.append(w)
                continue
            tag = "".join(dict.fromkeys(source for _, source in unique))
            out[w] = [tag, *(text for text, _ in unique)]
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
