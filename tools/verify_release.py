"""스토어에 올리기 전 릴리스 빌드(AAB) 점검.

실행 (word_game 폴더에서, 릴리스 빌드 직후):
  py -3 tools/verify_release.py
  py -3 tools/verify_release.py --allow-test-ads     # 내부 테스트용으로 테스트 광고를 일부러 넣은 빌드

하나라도 실패하면 종료 코드 1. 점검 항목:
  1. AAB 안에 키 파일, 비밀 설정 파일이 없는지
  2. 업로드 키로 서명됐는지 (디버그 키 아님)
  3. 디버그 가능 설정, 평문 통신 허용이 없는지
  4. 테스트 광고 ID(구글 공개 테스트 ID)가 남아 있지 않은지 (AdMob 앱 ID, 광고 단위 ID 모두)
  5. Play 게임즈 앱 ID가 실제 값인지, 단어 제보를 받을 Firebase 프로젝트 ID가 들어갔는지
  6. 권한이 허용 목록 안에 있는지 (새 권한이 생기면 알려줌)
  7. 코드 축소(R8)가 리플렉션으로 만드는 클래스의 생성자를 지우지 않았는지
     (2026-11-27 WorkDatabase 생성자가 지워져 시작하자마자 죽은 사고 재발 방지)
  8. 사용 기록이 꺼진 채 시작하고 광고 ID를 쓰지 않는지, 켠 빌드라면 Firebase 앱 ID가 들어갔는지

이 스크립트는 파일만 검사한다. 업로드 전에 같은 설정의 릴리스 APK를 에뮬레이터에 깔아 직접 켜 볼 것.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = os.path.join(ROOT, 'app')
AAB = os.path.join(APP, 'build', 'app', 'outputs', 'bundle', 'release', 'app-release.aab')
MANIFEST = os.path.join(APP, 'build', 'app', 'intermediates', 'merged_manifest', 'release',
                        'processReleaseMainManifest', 'AndroidManifest.xml')
KEYTOOL_CANDIDATES = [r'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe', 'keytool']

PACKAGE = 'com.chosunglove.chosungquiz'
# 업로드 키 인증서 SHA-256 (공개돼도 되는 값. 키를 바꾸면 여기도 바꾼다)
UPLOAD_CERT_SHA256 = '18:89:C8:2B:68:14:F2:15:7E:77:9B:7D:8D:33:6A:62:4C:A7:7E:BF:2E:D9:3A:05:B1:73:84:7E:51:BF:DB:44'
GOOGLE_TEST_PUBLISHER = '3940256099942544'  # 구글 공개 테스트 광고 계정 번호

ALLOWED_PERMISSIONS = {
    'android.permission.INTERNET',                        # 광고, 랭킹
    'android.permission.ACCESS_NETWORK_STATE',            # 광고 SDK
    'com.google.android.gms.permission.AD_ID',            # 광고 ID (Play Console에 "광고 ID 사용" 신고)
    'android.permission.ACCESS_ADSERVICES_AD_ID',         # 광고 SDK (Privacy Sandbox)
    'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
    'android.permission.ACCESS_ADSERVICES_TOPICS',
    'android.permission.WAKE_LOCK',                       # WorkManager (광고, Play 서비스 라이브러리)
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.RECEIVE_BOOT_COMPLETED',          # WorkManager, 재부팅 뒤 알림 다시 예약
    'android.permission.POST_NOTIFICATIONS',              # 오늘의 초성 알림 (사용자가 켤 때만 요청)
    'android.permission.VIBRATE',                         # 알림 진동
    'com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE',  # 사용 기록 (설치 경로 확인)
    f'{PACKAGE}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION', # AndroidX 내부용
}
FORBIDDEN_FILES = re.compile(r'(\.jks|\.keystore|key\.properties|release\.json|google-services\.json|\.pem|\.p12|\.env)$', re.I)

failures = []
warnings = []


def ok(msg):
    print(f'  통과  {msg}')


def fail(msg):
    print(f'  실패  {msg}')
    failures.append(msg)


def warn(msg):
    print(f'  주의  {msg}')
    warnings.append(msg)


def keytool():
    for k in KEYTOOL_CANDIDATES:
        if os.path.exists(k) or k == 'keytool':
            return k
    return 'keytool'


def check_files(z):
    print('[1] AAB 안의 파일')
    bad = [n for n in z.namelist() if FORBIDDEN_FILES.search(n)]
    if bad:
        fail('키나 비밀 설정 파일이 들어 있음: ' + ', '.join(bad))
    else:
        ok('키 파일, 비밀 설정 파일 없음')
    if any('/ic_notification.' in n for n in z.namelist()):
        ok('알림 아이콘 들어 있음')
    else:
        fail('알림 아이콘이 축소로 지워짐. 알림이 뜨지 않는다 (res/raw/keep.xml 확인)')


def check_signature():
    print('[2] 서명')
    out = subprocess.run([keytool(), '-J-Duser.language=en', '-printcert', '-jarfile', AAB],
                         capture_output=True, text=True, errors='replace').stdout
    owner = re.search(r'Owner: (.+)', out)
    sha = re.search(r'SHA256: ([0-9A-F:]+)', out)
    if not sha:
        fail('서명 정보를 읽지 못함 (서명되지 않은 AAB?)')
        return
    if 'Android Debug' in (owner.group(1) if owner else ''):
        fail('디버그 키로 서명됨. android/key.properties가 있는지 확인')
    elif sha.group(1) != UPLOAD_CERT_SHA256:
        fail(f'업로드 키가 아님: {sha.group(1)}')
    else:
        ok(f'업로드 키로 서명됨 ({owner.group(1) if owner else ""})')


def check_manifest(allow_test_ads):
    print('[3] 매니페스트 (릴리스 빌드에서 합쳐진 것)')
    if not os.path.exists(MANIFEST):
        fail(f'합쳐진 매니페스트가 없음: {MANIFEST}')
        return
    if os.path.getmtime(MANIFEST) + 600 < os.path.getmtime(AAB):
        warn('매니페스트가 AAB보다 오래됨. 방금 빌드한 것이 맞는지 확인')
    m = open(MANIFEST, encoding='utf-8').read()

    if f'package="{PACKAGE}"' in m:
        ok(f'패키지 ID {PACKAGE}')
    else:
        fail('패키지 ID가 다름')
    if 'android:debuggable="true"' in m:
        fail('debuggable=true')
    else:
        ok('디버그 불가')
    if 'android:usesCleartextTraffic="true"' in m:
        fail('평문(http) 통신 허용됨')
    else:
        ok('평문 통신 허용 안 함')

    app_id = re.search(r'com\.google\.android\.gms\.ads\.APPLICATION_ID"\s+android:value="([^"]+)"', m)
    if not app_id:
        fail('AdMob 앱 ID 없음 (앱이 시작 때 죽는다)')
    elif GOOGLE_TEST_PUBLISHER in app_id.group(1):
        (warn if allow_test_ads else fail)('AdMob 앱 ID가 구글 테스트 ID. android/key.properties에 admobAppId를 넣을 것')
    else:
        ok('AdMob 앱 ID가 실제 값')

    perms = set(re.findall(r'uses-permission[^>]*android:name="([^"]+)"', m))
    extra = sorted(perms - ALLOWED_PERMISSIONS)
    if extra:
        fail('허용 목록에 없는 권한: ' + ', '.join(extra) + ' (필요하면 Play Console 신고 후 목록에 추가)')
    else:
        ok(f'권한 {len(perms)}개 모두 허용 목록 안')


def check_pgs(z, allow_test_ads):
    print('[4] Play 게임즈 앱 ID')
    # AAB 안의 리소스 테이블(base/resources.pb)에서 직접 읽는다. 빌드 중간 파일은 빌드 방식에 따라 없을 수 있다.
    found = None
    try:
        res = z.read('base/resources.pb')
        i = res.find(b'pgs_app_id')
        if i >= 0:
            # 값은 protobuf 문자열 필드: 0x0A, 길이 1바이트, 숫자 문자열. 길이가 맞는 첫 숫자열을 값으로 본다
            for m in re.finditer(rb'\n([\x01-\x20])([0-9]+)', res[i:i + 160]):
                if m.group(1)[0] == len(m.group(2)):
                    found = m.group(2).decode()
                    break
    except KeyError:
        pass
    if found is None:
        fail('AAB 리소스에서 pgs_app_id를 찾지 못함')
    elif found == '0':
        (warn if allow_test_ads else fail)('Play 게임즈 앱 ID가 실제 값이 아님 (0). android/key.properties에 pgsAppId를 넣을 것')
    else:
        ok(f'Play 게임즈 앱 ID가 숫자 값 ({found})')


def check_dart_values(z, allow_test_ads):
    print('[5] 앱 코드 안의 광고 단위 ID, 랭킹 ID')
    libs = [n for n in z.namelist() if n.endswith('/libapp.so')]
    if not libs:
        fail('libapp.so가 없음 (Flutter 빌드가 맞는지 확인)')
        return
    data = b''.join(z.read(n) for n in libs)
    if f'ca-app-pub-{GOOGLE_TEST_PUBLISHER}/'.encode() in data:
        (warn if allow_test_ads else fail)('테스트 광고 단위 ID가 들어 있음. --dart-define-from-file=env/release.json으로 빌드할 것')
    else:
        ok('테스트 광고 단위 ID 없음')
    if re.search(rb'CgkI[0-9A-Za-z_-]{6,}', data):
        ok('랭킹(리더보드) ID 들어 있음')
    else:
        (warn if allow_test_ads else fail)('랭킹 ID가 없음. 랭킹 버튼이 "준비 중"으로 나간다')
    env = os.path.join(APP, 'env', 'release.json')
    project = json.load(open(env, encoding='utf-8')).get('WORD_REPORT_PROJECT_ID', '') if os.path.exists(env) else ''
    if project and project.encode() in data:
        ok('단어 제보용 Firebase 프로젝트 ID 들어 있음')
    else:
        (warn if allow_test_ads else fail)('단어 제보용 프로젝트 ID가 없음. 제보 버튼이 나오지 않는다 (docs/firebase-setup.md)')
    if b'http://10.0.2.2' in data:
        fail('단어 제보 주소가 개발용 가짜 서버로 되어 있음')


# R8이 지우면 안 되는 생성자 (seeds.txt = R8이 보존한 항목 목록)
REQUIRED_SEEDS = [
    'androidx.work.impl.WorkDatabase_Impl: WorkDatabase_Impl()',      # 없으면 앱 시작 즉시 종료
    'androidx.work.OverwritingInputMerger: OverwritingInputMerger()',  # 없으면 광고 SDK 백그라운드 작업 실패
    'androidx.work.ArrayCreatingInputMerger: ArrayCreatingInputMerger()',
]


def check_r8():
    print('[6] 코드 축소(R8) 보존')
    seeds = os.path.join(APP, 'build', 'app', 'outputs', 'mapping', 'release', 'seeds.txt')
    if not os.path.exists(seeds):
        fail('seeds.txt가 없음 (릴리스 빌드가 맞는지 확인)')
        return
    if os.path.getmtime(seeds) + 600 < os.path.getmtime(AAB):
        warn('seeds.txt가 AAB보다 오래됨. 방금 빌드한 것이 맞는지 확인')
    text = open(seeds, encoding='utf-8').read()
    missing = [r for r in REQUIRED_SEEDS if r not in text]
    if missing:
        fail('지워지면 안 되는 생성자가 지워짐: ' + ', '.join(missing) + ' (android/app/proguard-rules.pro 확인)')
    else:
        ok(f'리플렉션용 생성자 {len(REQUIRED_SEEDS)}개 보존됨')


# 사용 기록(Firebase Analytics)에서 꺼 둔 것. 개인정보처리방침과 맞아야 한다
USAGE_FLAGS_OFF = [
    'firebase_analytics_collection_enabled',
    'google_analytics_adid_collection_enabled',
    'google_analytics_ssaid_collection_enabled',
    'google_analytics_automatic_screen_reporting_enabled',
    'google_analytics_default_allow_ad_storage',
    'google_analytics_default_allow_ad_user_data',
    'google_analytics_default_allow_ad_personalization_signals',
]


def check_usage_log(z):
    print('[7] 사용 기록')
    m = open(MANIFEST, encoding='utf-8').read() if os.path.exists(MANIFEST) else ''
    missing = [f for f in USAGE_FLAGS_OFF if not re.search(rf'android:name="{f}"\s+android:value="false"', m)]
    if missing:
        fail('꺼져 있어야 하는 수집 설정이 없음: ' + ', '.join(missing))
    else:
        ok('꺼진 채 시작, 광고 ID와 광고용 신호 끔')
    env = os.path.join(APP, 'env', 'release.json')
    on = os.path.exists(env) and json.load(open(env, encoding='utf-8')).get('USAGE_LOG') == 'on'
    if not on:
        ok('사용 기록을 보내지 않는 빌드 (USAGE_LOG 없음)')
    elif b'google_app_id' in z.read('base/resources.pb'):
        ok('Firebase 앱 ID 들어 있음')
    else:
        fail('USAGE_LOG가 켜져 있는데 Firebase 앱 ID가 없음 (app/env/google-services.json 확인)')


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--allow-test-ads', action='store_true', help='테스트 광고, 랭킹 미설정을 실패 대신 주의로')
    args = p.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')

    if not os.path.exists(AAB):
        print(f'AAB가 없음: {AAB}\n먼저 app 폴더에서 flutter build appbundle --release --dart-define-from-file=env/release.json')
        return 1
    print(f'점검 대상: {AAB}')
    with zipfile.ZipFile(AAB) as z:
        check_files(z)
        check_signature()
        check_manifest(args.allow_test_ads)
        check_pgs(z, args.allow_test_ads)
        check_dart_values(z, args.allow_test_ads)
        check_usage_log(z)
    check_r8()

    print()
    if failures:
        print(f'결과: 실패 {len(failures)}건, 주의 {len(warnings)}건. 올리기 전에 고칠 것')
        return 1
    print(f'결과: 통과 (주의 {len(warnings)}건)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
