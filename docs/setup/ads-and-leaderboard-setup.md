# 광고(AdMob)와 랭킹(Play 게임즈) 설정 안내

코드는 이미 들어가 있다. 아래 ID만 채우면 실제 광고와 랭킹이 켜진다.

## 지금 상태 (ID를 넣기 전)

| 항목 | 동작 |
|---|---|
| 광고 | 구글 공식 테스트 광고가 나온다. 눌러도 안전하고 수익은 없다 |
| 랭킹 | 꺼져 있다. 홈의 랭킹 버튼이 "랭킹 (준비 중)"으로 비활성화 |
| 앱 안정성 | ID가 없어도 앱은 정상 동작한다 (에뮬레이터에서 확인) |

## ID를 넣는 곳 (두 파일 모두 git 제외)

**1. `app/android/key.properties`** (서명 키 정보가 있는 그 파일에 두 줄 추가)
```
admobAppId=ca-app-pub-xxxxxxxxxxxxxxxx~yyyyyyyyyy
pgsAppId=123456789012
```

**2. `app/env/release.json`** (`app/env/release.example.json`을 복사해서 만든다)
```json
{
  "ADMOB_REWARDED_PRACTICE_REVIVE": "ca-app-pub-xxxxxxxxxxxxxxxx/1111111111",
  "ADMOB_REWARDED_DAILY_REVIVE": "ca-app-pub-xxxxxxxxxxxxxxxx/3333333333",
  "ADMOB_REWARDED_MISSED_WORDS": "ca-app-pub-xxxxxxxxxxxxxxxx/2222222222",
  "ADMOB_REWARDED_STREAK_SHIELD": "ca-app-pub-xxxxxxxxxxxxxxxx/4444444444",
  "ADMOB_TEST_DEVICE_IDS": "",
  "PGS_LEADERBOARD_DAILY": "CgkIxxxxxxxxxxxxxxxx"
}
```

## 계정 정보 (공개돼도 되는 값)

- 게시자 ID: `pub-7335927874680363` (AdMob과 AdSense 공통)
- AdMob 앱 ID는 `ca-app-pub-7335927874680363~숫자` 형태가 된다
- app-ads.txt는 `site-root/app-ads.txt`에 미리 만들어 둠

## AdMob 설정 순서

1. [admob.google.com](https://admob.google.com) 가입 (개인 구글 계정 추천, 수익 지급은 본인 명의)
2. **앱 추가**: Android, 아직 스토어에 없으면 "아니요"로 만들고 출시 후 스토어 앱과 연결
3. 만든 앱의 **앱 ID**(`~`가 들어간 것) → `key.properties`의 `admobAppId`
4. **광고 단위 4개** 만들기, 형식은 모두 "보상형"
   - `연습 부활` → `ADMOB_REWARDED_PRACTICE_REVIVE`
   - `오늘의 초성 부활` → `ADMOB_REWARDED_DAILY_REVIVE`
   - `놓친 단어 더 보기` → `ADMOB_REWARDED_MISSED_WORDS`
   - `연속 보호권` → `ADMOB_REWARDED_STREAK_SHIELD` (1.1부터)
   - 보상 수량과 항목은 아무 값이나 괜찮다 (앱은 "끝까지 봤는지"만 쓴다)
5. **배포 국가를 대한민국만으로 시작하면** 유럽 동의(GDPR) 메시지는 필요 없다. 나중에 해외로 넓히면 AdMob의 "개인정보 보호 및 메시지"에서 동의 메시지를 만들면 앱이 알아서 띄운다 (코드에 이미 들어 있음)
6. **app-ads.txt** (출시 후): AdMob이 안내하는 한 줄을 개발자 웹사이트 **최상위 주소**에 올려야 광고 수익이 제대로 잡힌다. 지금 웹사이트(`caayde.github.io/app-policies/`)는 하위 경로라 안 되고, GitHub에 `caayde.github.io`라는 이름의 저장소를 만들어 `app-ads.txt`를 올리면 된다. 스토어 등록정보의 웹사이트도 `https://caayde.github.io`로 맞춘다

**절대 하지 말 것**: 실제 광고 ID가 들어간 빌드에서 본인 광고를 누르는 것 (무효 트래픽으로 계정 정지 위험). 실제 ID로 확인해야 하면 `ADMOB_TEST_DEVICE_IDS`에 기기 ID를 넣는다. 기기 ID는 앱 실행 후 logcat에서 `setTestDeviceIds` 문구로 찾는다.

## Play 게임즈 서비스 설정 순서 (Play Console에 앱을 만든 뒤)

1. Play Console > 앱 > **Play 게임즈 서비스 > 설정 및 관리 > 구성** > "새 게임 만들기"
2. 화면 위의 **프로젝트 ID**(숫자) → `key.properties`의 `pgsAppId`
3. **사용자 인증 정보 추가 > Android**: 안내에 따라 Google Cloud의 OAuth 동의 화면을 만들고, 패키지 `com.chosunglove.chosungquiz`와 **SHA-1 지문 4개**를 각각 등록 (지문 하나에 사용자 인증 정보 하나)
   - 업로드 키: `A3:5D:CB:08:83:E0:AA:F2:A9:A9:37:74:2A:FB:99:C1:E8:4B:DF:B6` (USB로 직접 설치한 빌드)
   - 앱 서명 키 (구글 보관, 2026-11-26 확인. 현재 키의 기존 지문과 양자 내성 지문, 이전 키까지 3개. 기기마다 받는 서명이 다를 수 있어 전부 등록):
     - `98:E1:98:5D:F2:3E:E3:38:D5:DD:87:2D:D3:0F:68:81:DB:33:EA:BA`
     - `A2:EE:A4:70:94:D4:B6:07:C1:D4:0F:2B:28:7B:70:24:60:47:A2:0A`
     - `EE:26:FF:53:F9:A5:3A:3F:FB:D7:0A:93:97:82:4D:10:E9:90:17:BB`
4. **리더보드 만들기**
   - 이름: 오늘의 초성
   - 점수 형식: 숫자, 소수점 없음
   - 정렬: **큰 값이 좋음** (출시 후 바꿀 수 없음)
   - 한도: 최소 0, 최대 500 (이상한 점수를 걸러냄)
   - 변조 방지: 켜기
   - 아이콘: `app/icon/play_store_512.png`
   - 만든 리더보드의 **ID**(CgkI로 시작) → `PGS_LEADERBOARD_DAILY`
5. **테스터**: 게임 서비스를 게시하기 전에는 "테스터"에 등록한 계정만 로그인된다. 비공개 테스트 테스터 계정을 여기에도 넣는다
6. 테스트가 끝나면 게임 서비스 변경사항을 **게시**한다

## 비공개 테스트 동안은 테스트 광고 (2026-11-26 결정)

테스터는 대부분 지인이라 광고를 누르기 쉽고, 새 AdMob 계정은 무효 클릭에 민감하다. 테스트 기간에는 광고 단위 ID를 넣지 않고 빌드해서 구글 테스트 광고가 나오게 한다 (AdMob 앱 ID는 실제 값 그대로).

```
flutter build appbundle --release --dart-define-from-file=env/closed-test.json
py -3 tools/verify_release.py --allow-test-ads
```
`env/closed-test.json`에는 랭킹 ID만 넣는다. 광고 키는 아예 쓰지 않는다 (빈 문자열로 쓰면 테스트 광고 대신 빈 ID가 들어간다). 정식 출시 때 `env/release.json`으로 다시 빌드하고 `--allow-test-ads` 없이 점검을 통과시킨다.

## 빌드와 점검

```
cd app
flutter build appbundle --release --dart-define-from-file=env/release.json
cd ..
py -3 tools/verify_release.py
```
점검이 "통과"여야 업로드한다. **그리고 같은 설정으로 릴리스 APK를 만들어 에뮬레이터에서 직접 켜 본다** (`flutter build apk --release --dart-define-from-file=...` 후 설치). 2026-11-27 버전 1, 2가 릴리스 빌드에서만 켜자마자 죽은 일이 있었다. 파일 검사만으로는 못 잡는다. 내부 테스트용으로 일부러 테스트 광고를 넣었으면 `--allow-test-ads`를 붙인다.

## 붙인 뒤 Play Console에서 바꿀 것

`docs/store/console-answers.md`의 ⚠️ 표시(B 버전) 답으로 바꾼다.
- 광고 포함: 예
- 광고 ID 사용: 예 (광고)
- 데이터 보안: AdMob 수집 항목, Play 게임즈 수집 항목 추가

## 앱 동작 규칙 (테스터 안내용)

**광고**
- 광고는 보여줄 가능성이 높을 때만 미리 불러온다: 마지막 목숨일 때, 놓친 단어가 더 있을 때. 연속 보호권 광고는 미리 불러오지 않고 누를 때 불러온다
- 연속 보호권 충전은 하루 1개, 최대 2개까지. 이미 끊긴 연속 기록은 되살리지 않는다
- 부활은 한 판에 한 번, 목숨 1개. 연습은 30초를 더 주고, 오늘의 초성은 시간을 더하지 않는다 (일부러 목숨을 잃고 부활하는 쪽이 랭킹에서 유리해지지 않게). 오늘의 초성은 남은 시간이 10초 이상일 때만 권한다
- 광고를 못 불러오면 보상 없이 "광고를 불러오지 못했어요" 안내. 부활은 다시 시도하거나 그만둘 수 있다
- 중간에 닫으면 보상 없음
- 광고 최대 등급 T, 맞춤 광고 사용

**랭킹**
- 오늘의 초성 점수만 올린다 (하루 한 번, 연습은 안 올림)
- 일간 랭킹은 한국 시간 오후 4시에 초기화된다. 초성이 바뀌는 시각과 같다
- 게임을 한 날과 올리는 날이 다르면 올리지 않는다 (다른 날 랭킹에 섞이는 것 방지)
- 로그인 창은 게임이 끝났을 때 앱을 켠 뒤 한 번만 뜬다. 거절해도 게임은 그대로
- 오프라인이라 못 올린 점수는 다음에 앱을 켤 때나 랭킹 버튼을 누를 때 올린다
