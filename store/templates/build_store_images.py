"""스토어 이미지 생성: 앱 화면(app/screenshots/out)에 제목을 얹어 1080x1920 PNG로 만든다.

실행 (word_game 폴더에서): py -3 store/templates/build_store_images.py   (Chrome 필요)
앱 화면을 바꾸려면 먼저 app 폴더에서
  flutter test screenshots/store_screenshots_test.dart --update-goldens
문구는 아래 SLIDES에서 고친다. <em>으로 감싼 부분이 주황색.
"""
import os
import shutil
import subprocess
import tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHOTS = os.path.join(ROOT, 'app', 'screenshots', 'out')
OUT = os.path.join(ROOT, 'store', 'images')
CHROME = r'C:\Program Files\Google\Chrome\Application\chrome.exe'


def file_url(path):
    return 'file:///' + path.replace(os.sep, '/')


FONT_X = file_url(os.path.join(ROOT, 'app', 'assets', 'fonts', 'Pretendard-ExtraBold.otf'))
FONT_S = file_url(os.path.join(ROOT, 'app', 'assets', 'fonts', 'Pretendard-SemiBold.otf'))

SLIDES = [
    ('s1_home', '매일 새로운 <em>초성</em>', '오후 4시마다 바뀌어요'),
    ('s3_game', '<em>60초</em> 동안 마구 입력', '생각나는 단어를 전부'),
    ('s4_result', '<em>희귀 단어</em>를 찾아라', '잘 안 쓰는 단어는 따로 표시'),
    ('s5_missed', '아, 이 단어가 <em>있었지</em>', '놓친 단어를 확인해요'),
    ('s0_howto', '규칙은 <em>간단해요</em>', '초성 맞는 2글자 단어면 1점'),
]

CSS = f"""
@font-face {{ font-family: PX; src: url("{FONT_X}"); }}
@font-face {{ font-family: PS; src: url("{FONT_S}"); }}
html, body {{ margin: 0; background: #F6F3EC; }}
em {{ font-style: normal; color: #FF5A36; }}
"""


def phone_html(shot, title, sub):
    src = file_url(os.path.join(SHOTS, shot + '.png'))
    return f"""<!DOCTYPE html><html><head><meta charset="utf-8"><style>{CSS}
body {{ width:1080px; height:1920px; overflow:hidden; position:relative; }}
.t {{ position:absolute; top:120px; width:100%; text-align:center; font-family:PX; font-size:84px; color:#1E1E1E; letter-spacing:-2px; }}
.s {{ position:absolute; top:240px; width:100%; text-align:center; font-family:PS; font-size:40px; color:#6E6A64; }}
.p {{ position:absolute; left:178px; top:360px; width:700px; padding:12px; background:#1E1E1E; border-radius:64px; }}
.p img {{ display:block; width:700px; border-radius:52px; }}
</style></head><body><div class="t">{title}</div><div class="s">{sub}</div>
<div class="p"><img src="{src}"></div></body></html>"""


def feature_html():
    svg = open(os.path.join(ROOT, 'app', 'icon', 'icon_master.svg'), encoding='utf-8').read()
    tiles = svg.split('<rect width="1024" height="1024" fill="#F6F3EC"/>')[1].replace('</svg>', '')
    return f"""<!DOCTYPE html><html><head><meta charset="utf-8"><style>{CSS}
body {{ width:1024px; height:500px; overflow:hidden; position:relative; }}
.icon {{ position:absolute; left:40px; top:30px; width:440px; height:440px; }}
.t {{ position:absolute; left:500px; top:150px; font-family:PX; font-size:76px; color:#1E1E1E; letter-spacing:-2px; }}
.s {{ position:absolute; left:504px; top:262px; font-family:PS; font-size:34px; color:#6E6A64; }}
</style></head><body>
<svg class="icon" xmlns="http://www.w3.org/2000/svg" viewBox="112 312 800 400">{tiles}</svg>
<div class="t">초성 하나, <em>60초</em></div><div class="s">몇 개나 떠올릴 수 있을까?</div></body></html>"""


def render(html, name, w, h):
    tmp = tempfile.mkdtemp()
    try:
        page = os.path.join(tmp, 'page.html')
        with open(page, 'w', encoding='utf-8') as f:
            f.write(html)
        png = os.path.join(tmp, 'out.png')
        subprocess.run(
            [CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files',
             f'--user-data-dir={os.path.join(tmp, "profile")}', f'--window-size={w},{h}',
             '--virtual-time-budget=4000', f'--screenshot={png}', file_url(page)],
            capture_output=True, timeout=120)
        # 스토어 규격: 알파 채널 없는 24비트 PNG
        Image.open(png).convert('RGB').save(os.path.join(OUT, name))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for i, (shot, title, sub) in enumerate(SLIDES, 1):
        render(phone_html(shot, title, sub), f'phone_{i}.png', 1080, 1920)
    render(feature_html(), 'feature_1024x500.png', 1024, 500)
    for f in sorted(os.listdir(OUT)):
        im = Image.open(os.path.join(OUT, f))
        print(f, im.size, im.mode)


if __name__ == '__main__':
    main()
