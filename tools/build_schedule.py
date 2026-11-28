"""오늘의 초성 일정표(schedule.json)를 만든다. build_dict.py를 먼저 실행할 것.

규칙
  - 흔한 단어가 MIN_COMMON개 이상인 2글자 초성만 후보
  - 고정 시드로 섞어서 매번 같은 결과
  - 연속한 두 날의 첫 초성이 같지 않게 배치
  - 날짜 기준: UTC-7 (구글 플레이 게임즈 일간 리더보드 초기화 = 한국 시간 오후 4시)
    앱에서 index = (UTC-7 날짜 - epoch) 일수 % len(list)

출력: app/assets/data/schedule.json  {"v":1, "epoch":"YYYY-MM-DD", "list":["ㄱㅅ", ...]}
실행: py -3 -I tools/build_schedule.py
"""
import json
import os
import random
import sys

sys.stdout.reconfigure(encoding="utf-8")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT = os.path.join(ROOT, "app", "assets", "data", "dict.json")
OUT = os.path.join(ROOT, "app", "assets", "data", "schedule.json")

MIN_COMMON = 30
EPOCH = "2026-12-13"  # 비공개 테스트 시작 예정일. 이 날이 1번 초성
SEED = 20261119


def main():
    with open(DICT, encoding="utf-8") as f:
        d = json.load(f)
    hidden = set(d.get("hidden", []))
    common = {k: [w for w in v if w not in hidden] for k, v in d["common"].items()}  # 놓친 단어로 보여줄 수 있는 것만
    pool = [k for k, v in common.items() if len(v) >= MIN_COMMON]
    rnd = random.Random(SEED)
    rnd.shuffle(pool)

    # 첫 초성이 연속으로 겹치지 않게 간단히 재배치
    ordered = []
    rest = pool[:]
    while rest:
        for i, c in enumerate(rest):
            if not ordered or ordered[-1][0] != c[0]:
                ordered.append(rest.pop(i))
                break
        else:
            ordered.append(rest.pop(0))

    with open(OUT, "w", encoding="utf-8") as f:
        json.dump({"v": 1, "epoch": EPOCH, "list": ordered}, f, ensure_ascii=False, indent=0)

    counts = sorted(len(common[k]) for k in ordered)
    print(f"후보 초성 {len(ordered)}개 = {len(ordered)}일치 (흔한 단어 {MIN_COMMON}개 이상)")
    print(f"초성별 흔한 단어 수: 최소 {counts[0]}, 중앙 {counts[len(counts)//2]}, 최대 {counts[-1]}")
    print("처음 14일 (비공개 테스트 기간):")
    for i, c in enumerate(ordered[:14]):
        print(f"  {i+1:2d}일차 {c}  흔한 {len(common[c]):3d} / 전체 {len(d['words'][c]):4d}  예: {', '.join(common[c][:6])}")


if __name__ == "__main__":
    main()
