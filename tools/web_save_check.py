"""Real exported-WebGL save/reload touch smoke, using visible canvas text and IndexedDB.

Run against a local HTTP server serving the exported build; never seeds or modifies storage.
"""
import io
import pathlib
import re
import subprocess
import sys
import time

from PIL import Image, ImageOps
import numpy as np
from playwright.sync_api import sync_playwright

URL, OUTPUT = sys.argv[1:3] if __name__ == "__main__" else ("", "/tmp/rush-browser-ocr")
shots = pathlib.Path(OUTPUT)
shots.mkdir(parents=True, exist_ok=True)

# Godot's Emscripten IDBFS stores the real save file in FILE_DATA. Read only.
READ_SAVE = """async () => {
  for (const db of await indexedDB.databases()) {
    const handle = await new Promise((ok, fail) => {
      const r = indexedDB.open(db.name); r.onsuccess = () => ok(r.result); r.onerror = fail;
    });
    try {
      if (!handle.objectStoreNames.contains('FILE_DATA')) continue;
      const store = handle.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA');
      const entries = await new Promise((ok, fail) => {
        const r = store.openCursor(); const out = [];
        r.onsuccess = () => { const c = r.result; if (!c) return ok(out);
          out.push([c.key, c.value]); c.continue(); }; r.onerror = fail;
      });
      for (const [key, value] of entries) {
        if (String(key).endsWith('/run.json') && value.contents)
          return JSON.parse(new TextDecoder().decode(value.contents));
      }
    } finally { handle.close(); }
  }
  return null;
}"""


def button_boxes(img):
    """Find solid diner/red/intro button backgrounds, then read the actual label."""
    pixels = np.asarray(img, dtype=np.int16)
    height, width = pixels.shape[:2]
    for rgb in [(121, 46, 42), (243, 234, 210), (43, 52, 72), (51, 64, 90), (133, 56, 51), (244, 236, 215)]:
        match = np.max(np.abs(pixels - rgb), axis=2) <= 9
        mask = bytearray(match.ravel().astype(np.uint8).tobytes())
        for start in np.flatnonzero(match.ravel()):
            start = int(start)
            if not mask[start]:
                continue
            stack = [start]
            mask[start] = 0
            x0 = x1 = start % width
            y0 = y1 = start // width
            area = 0
            while stack:
                pos = stack.pop()
                x, y = pos % width, pos // width
                x0, x1 = min(x0, x), max(x1, x)
                y0, y1 = min(y0, y), max(y1, y)
                area += 1
                for n in (pos - 1 if x else -1, pos + 1 if x < width - 1 else -1,
                          pos - width if y else -1, pos + width if y < height - 1 else -1):
                    if n >= 0 and mask[n]:
                        mask[n] = 0
                        stack.append(n)
            if x1 - x0 >= 65 and 22 <= y1 - y0 <= 120 and area >= (x1-x0)*(y1-y0)*0.5:
                yield x0, y0, x1+1, y1+1


def labels(img):
    for box in button_boxes(img):
        x0, y0, x1, y1 = box
        crop = ImageOps.autocontrast(img.crop(box).convert('L'))
        if np.asarray(crop).mean() < 128:
            crop = ImageOps.invert(crop)
        crop = crop.resize((crop.width * 3, crop.height * 3))
        data = io.BytesIO()
        crop.save(data, format='PNG')
        raw = subprocess.run(['tesseract', 'stdin', 'stdout', '--psm', '7'],
                             input=data.getvalue(), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             check=True).stdout.decode().strip().upper()
        yield re.sub(r'[^A-Z0-9 ]', '', raw), ((x0+x1)//2, (y0+y1)//2)


def lines(page):
    return labels(Image.open(io.BytesIO(page.screenshot())).convert('RGB'))


def find(page, pattern, timeout=60, tap=False):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        found = list(lines(page))
        for text, xy in found:
            if re.search(pattern, text):
                if tap:
                    page.touchscreen.tap(*xy)
                    page.wait_for_timeout(500)
                return xy
        page.wait_for_timeout(750)
    page.screenshot(path=str(shots / 'failure.png'))
    raise AssertionError(f'Visible canvas text missing: {pattern}; last OCR: {found}')


FRY = (150, 402)   # the FRY station's middle on this 390x780 screen (service 1)


def cold_close(ctx, page):
    """The tab closes with no warning to the game; a new one opens on the same storage."""
    page.close(run_before_unload=False)
    page = ctx.new_page()
    page.goto(URL, wait_until='load')
    return page


def save_matching(page, predicate, timeout=40):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        saved = page.evaluate(READ_SAVE)
        if saved and predicate(saved):
            return saved
        page.wait_for_timeout(1000)
    raise AssertionError(f'Persisted save not in expected state: {saved}')


def shot(page, name):
    page.screenshot(path=str(shots / f'{name}.png'))


if __name__ == "__main__":
    with sync_playwright() as pw:
        browser = pw.chromium.launch(args=['--use-gl=angle', '--use-angle=swiftshader',
                                           '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
        ctx = browser.new_context(viewport={'width': 390, 'height': 780}, has_touch=True,
                                  is_mobile=True, device_scale_factor=1)
        page = ctx.new_page()
        page.goto(URL, wait_until='load')
        find(page, r'^SKIP$', tap=True)
        find(page, r'^NEW GAME$', tap=True)
        find(page, r'^END TURN', tap=True)
        find(page, r'^PAUSE$', tap=True)
        find(page, r'^RESUME$')
        old = save_matching(page, lambda s: s.get('kitchen', {}).get('turn', 0) > 0)
        shot(page, 'saved_active_turn')
        page.reload(wait_until='load')
        find(page, r'^CONTINUE.*MONDAY')
        shot(page, 'reload_title')
        find(page, r'^NEW GAME$', tap=True)
        find(page, r'^KEEP NIGHT$')
        shot(page, 'discard_confirmation')
        find(page, r'^KEEP NIGHT$', tap=True)
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        find(page, r'^PAUSE$', tap=True)
        find(page, r'^RESUME$')
        resumed = save_matching(page, lambda s: s.get('_saved_at', 0) > old['_saved_at'] and
                                s.get('kitchen', {}).get('turn') == old['kitchen']['turn'])
        shot(page, 'continued_active_turn')
        differences = {k: (old['kitchen'].get(k), resumed['kitchen'].get(k))
                       for k in old['kitchen'].keys() | resumed['kitchen'].keys()
                       if old['kitchen'].get(k) != resumed['kitchen'].get(k)}
        assert not differences, f'active kitchen changed after Continue: {differences}'
        find(page, r'^QUIT TO TITLE$', tap=True)
        find(page, r'^NEW GAME$', tap=True)
        find(page, r'^DISCARD.*NEW GAME$', tap=True)
        find(page, r'^PAUSE$', tap=True)
        fresh = save_matching(page, lambda s: s.get('_saved_at', 0) > resumed['_saved_at'] and
                                 s.get('kitchen', {}).get('turn') == 0)
        assert fresh['level'] == 1 and fresh['cash'] == 0 and not fresh['perks']
        shot(page, 'discarded_fresh_night')
        page.reload(wait_until='load')
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        find(page, r'^PAUSE$', tap=True)
        find(page, r'^RESUME$')
        save_matching(page, lambda s: s.get('_saved_at', 0) > fresh['_saved_at'] and
                             s.get('kitchen', {}).get('turn') == 0)
        shot(page, 'fresh_night_reloaded')
        # Cold closes (Vig, build 181): the tab goes away with no PAUSE, no quit and no wait for the save.
        # Each time the reopened game must hold the last thing the player saw happen.
        find(page, r'^RESUME$', tap=True)
        find(page, r'^END TURN')
        page.touchscreen.tap(*FRY)   # DEV walks from the grill
        find(page, r'^UNDO$')
        page = cold_close(ctx, page)
        walked = save_matching(page, lambda s: s.get('kitchen', {}).get('turn') == 0, timeout=5)
        assert walked['kitchen']['crew'][0]['at'] == 1 and walked['undo'] and not walked['undo_used'], walked
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        shot(page, 'cold_close_walk_kept')
        find(page, r'^UNDO$', tap=True)
        page = cold_close(ctx, page)
        undone = save_matching(page, lambda s: s.get('kitchen', {}).get('turn') == 0, timeout=5)
        assert undone['kitchen']['crew'][0]['at'] == 0 and undone['undo_used'], undone
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        find(page, r'^END TURN', tap=True)
        page = cold_close(ctx, page)
        ended = save_matching(page, lambda s: 'kitchen' in s, timeout=5)
        assert ended['kitchen']['turn'] == 1 and not ended['undo_used'], ended
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        find(page, r'^PAUSE$')
        shot(page, 'cold_close_minute_kept')
        print('WEB COLD CLOSE PASS')
        browser.close()
        print('WEB SAVE RELOAD CONTINUE DISCARD PASS')
