# 초성퀴즈 - 단어를 맞혀봐!

60초 동안 주어진 초성의 2글자 단어를 최대한 많이 입력하는 안드로이드 게임입니다. Flutter로 만들었습니다.

- 오늘의 초성: 하루 한 번, 한국 시간 오후 4시에 교체. Play 게임즈 일간 랭킹
- 연습 모드: 횟수 제한 없음
- 보상형 광고(부활, 놓친 단어 더 보기), 결과 이미지 공유
- 패키지 ID: `com.chosunglove.chosungquiz`
- 상태(2026-12-24): 정식 출시 중(1.2.0+10)

## 폴더 구조

| 경로 | 내용 |
|---|---|
| `app/` | Flutter 앱. 공통 모듈은 `lib/core/`, 게임 규칙은 `lib/game/` |
| `app/third_party/games_services/` | 앱 종료 버그를 고친 플러그인 사본 ([PATCHES.md](app/third_party/games_services/PATCHES.md)) |
| `tools/` | 사전과 일정표 생성, 릴리스 점검 스크립트 |
| `store/` | 스토어 이미지와 생성 스크립트 |
| `docs/` | 문서 모음 ([목록](docs/README.md)) |
| `icon_candidates/`, `site-root/` | 아이콘 후보, `app-ads.txt` |

## 실행과 빌드

`app` 폴더에서 실행합니다.

```sh
flutter pub get
flutter test
flutter run                      # 설정 파일이 없으면 구글 테스트 광고, 랭킹 꺼짐
```

릴리스 빌드에는 저장소에 없는 파일이 필요합니다. 만드는 방법은 [광고와 랭킹 설정](docs/setup/ads-and-leaderboard-setup.md)에 있습니다.

- `app/android/key.properties`와 업로드 키(`.jks`)
- `app/env/closed-test.json`(테스트 광고) 또는 `app/env/release.json`(실제 광고). 형식은 `app/env/release.example.json`

```sh
flutter build appbundle --release --dart-define-from-file=env/closed-test.json
cd .. && py -3 tools/verify_release.py --allow-test-ads
```

릴리스 빌드에는 자바 21 이상이 필요합니다(AGP 9.3.1). 기본 자바가 17이면 빌드 전에 Android Studio의 자바를 지정합니다(Git Bash 기준).

```sh
export GRADLE_OPTS='-Dorg.gradle.java.home="C:/Program Files/Android/Android Studio/jbr"'
```

업로드 전에는 같은 설정의 릴리스 APK를 에뮬레이터에 설치해 직접 실행해 봅니다. 디버그 빌드에서는 나타나지 않는 문제가 있었습니다([개발 기록](docs/devlog.md)).

## 사전 데이터

표준국어대사전, 우리말샘, 한국어기초사전(국립국어원)을 가공해 `app/assets/data/dict.json`(단어 판정)과 `meanings/`(뜻풀이, 초성마다 파일 하나)를 만듭니다. 순서는 [`extract_nikl.py`](tools/extract_nikl.py) → [`build_dict.py`](tools/build_dict.py) → [`build_meanings.py`](tools/build_meanings.py)입니다. 라이선스와 출처 표기는 앱의 라이선스 화면과 [`tools/build_dict.py`](tools/build_dict.py)를 참고하세요. 원본 파일은 용량 때문에 저장소에 넣지 않습니다.
