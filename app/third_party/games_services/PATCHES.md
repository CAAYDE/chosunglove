# games_services 5.3.0 사본 (초성퀴즈 패치)

pub.dev의 games_services 5.3.0(MIT, LICENSE 참고)을 그대로 복사하고 아래만 고쳤다. 고친 곳은 `[초성퀴즈 패치]` 주석으로 표시.

## 1. 플레이어가 null일 때 앱이 꺼지는 문제 (2026-11-27)
- 파일: `android/src/main/kotlin/com/abedalkareem/games_services/Auth.kt`
- 원본: `onListen`(GameAuth.player 구독)과 `getPlayerProfileImage`가 `playersClient.currentPlayer`의 결과를 null 확인 없이 쓴다.
  인증은 됐는데 플레이어 정보가 없는 경우(콘솔 설정 문제, Play 게임즈 테스터가 아닌 계정 등) NullPointerException이 메인 스레드에서 나서 앱 전체가 종료된다.
  같은 파일의 `signIn`은 이미 null을 확인한다.
- 수정: null이면 오류(failed_to_authenticate)로 돌려준다. 앱 쪽 `isSignedIn`은 오류를 "로그인 안 됨"으로 처리한다.
- 증상: 갤럭시 A31(버전 3)에서 앱을 켜고 1초쯤 뒤 꺼짐. 앱 시작 때 못 올린 오늘 점수를 올리려고 로그인 상태를 확인하는 시점.

## 2. 순위를 불러올 때 프로필 이미지를 받지 않음 (2026-12-22)
- 파일: `android/src/main/kotlin/com/abedalkareem/games_services/Leaderboards.kt`
- 원본: `loadLeaderboardScores`와 `getPlayerScoreObject`가 사람마다 프로필 이미지를 하나씩 차례로 받는다. 25명이면 오래 걸리고, 이미지 콜백이 오지 않으면 응답이 끝내 오지 않는다.
- 수정: 앱에서 이미지를 쓰지 않으므로 받지 않고 null로 돌려준다. 닉네임이 null이면 빈 문자열로 바꾼다.

## 업데이트할 때
원본 새 버전에서 이 문제가 고쳐졌는지 확인하고, 고쳐졌으면 사본을 지우고 pubspec.yaml을 pub.dev 버전으로 되돌린다.
