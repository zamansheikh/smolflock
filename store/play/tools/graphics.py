#!/usr/bin/env python3
"""Makes the pictures for Google Play from real screenshots.

    python3 store/play/tools/graphics.py <folder with screenshots>

Needs Google Chrome and ffmpeg. The screenshots are 1080 by 2400 and named as in SHOTS.
"""
import pathlib, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]
OUT = ROOT / 'store/play/graphics'
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'

# file, the line above it in English, in Bengali
SHOTS = [
    ('chat', 'Your own AI,<br>on your own phone', 'নিজের ফোনেই<br>নিজের AI'),
    ('team', 'Your devices answer<br>as a team', 'আপনার ডিভাইসগুলো<br>মিলে উত্তর দেয়'),
    ('bengali', 'Ask in your language', 'প্রশ্ন করুন<br>নিজের ভাষায়'),
    ('flock', 'Every device has<br>its own talent', 'একেক ডিভাইস<br>একেক কাজে দক্ষ'),
    ('models', 'Choose a model.<br>All of them are free', 'মডেল বেছে নিন,<br>সবই ফ্রি'),
    ('about', 'No account. No ads.<br>No tracking.', 'অ্যাকাউন্ট নেই,<br>বিজ্ঞাপন নেই'),
]

STYLE = f"""
@font-face {{ font-family: Jakarta; src: url('file://{ROOT}/website/assets/plus-jakarta-sans.woff2'); font-weight: 200 800; }}
* {{ margin: 0; box-sizing: border-box; }}
body {{ width: 100vw; height: 100vh; overflow: hidden; color: #fff4dc; font-family: Jakarta, 'Kohinoor Bangla', sans-serif;
  background: linear-gradient(160deg, #1d3f59, #0a1724); }}
"""


def draw(name, width, height, body, style):
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / name).parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        page = pathlib.Path(folder) / 'page.html'
        page.write_text(f'<!doctype html><meta charset="utf-8"><style>{STYLE}{style}</style>{body}')
        subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars',
                        '--allow-file-access-from-files', f'--user-data-dir={folder}/profile',
                        f'--window-size={width},{height}', '--force-device-scale-factor=1',
                        f'--screenshot={OUT / name}', f'file://{page}'],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print(OUT / name)


def main():
    icon = f'file://{ROOT}/docs/assets/icon.svg'
    mark = f'file://{ROOT}/website/assets/mark.svg'
    draw('icon-512.png', 512, 512, f'<img src="{icon}">', # Google rounds the corners itself, so ours are filled.
         'body { background: linear-gradient(135deg, #1d3f59, #0a1724); } img { width: 512px; height: 512px; display: block; }')
    # Google wants this one with an alpha channel.
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', OUT / 'icon-512.png', '-pix_fmt', 'rgba',
                    OUT / 'icon.png'], check=True)
    (OUT / 'icon.png').replace(OUT / 'icon-512.png')
    draw('feature-graphic.png', 1024, 500, f"""
      <img src="{mark}"><div><h1>Your own AI.<br>Free and private.</h1><p>Runs on your phones and computers</p></div>""", """
      body { display: flex; align-items: center; gap: 56px; padding: 0 70px; }
      img { width: 290px; } h1 { font-size: 62px; font-weight: 800; letter-spacing: -0.035em; line-height: 1.08; }
      p { margin-top: 20px; font-size: 27px; color: #b3c5d2; font-weight: 500; }""")
    shots = pathlib.Path(sys.argv[1]).resolve()
    for number, (file, *texts) in enumerate(SHOTS, 1):
        for language, text in zip(('en-US', 'bn-BD'), texts):
            draw(f'{language}/{number}-{file}.png', 1080, 1920, f"""
              <h1>{text}</h1><div class="phone"><img src="file://{shots / file}.png"></div>""", """
              body { display: flex; flex-direction: column; align-items: center; }
              h1 { height: 330px; display: flex; align-items: center; text-align: center; font-size: 74px; font-weight: 800;
                   letter-spacing: -0.03em; line-height: 1.14; padding-top: 26px; }
              .phone { width: 700px; flex: none; border: 12px solid #05101a; border-radius: 66px; overflow: hidden;
                       box-shadow: 0 0 0 2px #35597333, 0 40px 120px #0009; }
              img { display: block; width: 100%; }""")


if __name__ == '__main__':
    main()
