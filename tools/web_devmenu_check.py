"""Release vs debug Web export: is the DEV MENU (and its FORCE TWIST pin) reachable? (Dec 1)

  python3 tools/web_devmenu_check.py URL OUTPUT release   -> F1 on the title opens nothing
  python3 tools/web_devmenu_check.py URL OUTPUT debug     -> F1 opens DEV MENU; FORCE TWIST cycles to CROSS PREP

Reads the real canvas with the same OCR as web_save_check.py. The debug run is the positive control:
it proves OCR sees the menu, so its absence in the release run means something.
"""
import sys
import time

import web_save_check as w
from playwright.sync_api import sync_playwright

URL, OUTPUT, MODE = sys.argv[1:4]
w.shots = w.pathlib.Path(OUTPUT)
w.shots.mkdir(parents=True, exist_ok=True)


def visible(page, pattern, seconds):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        for text, xy in w.lines(page):
            if w.re.search(pattern, text):
                return xy
        page.wait_for_timeout(500)
    return None


with sync_playwright() as pw:
    browser = pw.chromium.launch(args=['--use-gl=angle', '--use-angle=swiftshader',
                                       '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
    ctx = browser.new_context(viewport={'width': 390, 'height': 780}, has_touch=True,
                              is_mobile=True, device_scale_factor=1)
    page = ctx.new_page()
    page.goto(URL, wait_until='load')
    w.find(page, r'^SKIP$', tap=True)
    w.find(page, r'^NEW GAME$')
    page.mouse.click(195, 60)          # focus the canvas on an empty spot, then the dev-menu key
    page.keyboard.press('F1')
    page.wait_for_timeout(1500)
    w.shot(page, f'{MODE}_after_f1')
    menu = visible(page, r'GOD MODE|FORCE TWIST|SKIP LEVEL', 10)
    if MODE == 'release':
        assert menu is None, 'release build opened the DEV MENU'
        print('WEB RELEASE HAS NO DEV MENU PASS')
    else:
        assert menu is not None, 'debug build: DEV MENU did not open on F1'
        pin = w.find(page, r'FORCE TWIST')
        for _ in range(8):             # RANDOM, then the seven twists in EVENT_IDS order
            if visible(page, r'FORCE TWIST.*CROSS', 2):
                break
            page.touchscreen.tap(*pin)
            page.wait_for_timeout(600)
        assert visible(page, r'FORCE TWIST.*CROSS', 5), 'debug build: FORCE TWIST never reached CROSS PREP'
        w.shot(page, 'debug_force_cross_prep')
        print('WEB DEBUG FORCE TWIST PASS')
    browser.close()
