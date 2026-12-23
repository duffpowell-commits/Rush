"""Real exported-WebGL save/reload touch smoke, using visible canvas text and IndexedDB.

Run against a local HTTP server serving the exported build. It never seeds storage, and only the last step changes
any: it wipes localStorage to check that the file alone keeps a lost night lost.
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

# Godot's Emscripten IDBFS stores the real save file in FILE_DATA, and the game keeps a second copy in
# localStorage. Read only, newest one wins, same as save_game.gd.
READ_SAVE = """async () => {
  let kept = null;
  try { kept = JSON.parse(localStorage.getItem('rush/run.json')); } catch (e) {}
  const newest = file => {
    const d = kept && (!file || (kept._n || 0) >= (file._n || 0)) ? kept : file;
    return d && !d._cleared ? d : null;
  };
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
          return newest(JSON.parse(new TextDecoder().decode(value.contents)));
      }
    } finally { handle.close(); }
  }
  return newest(null);
}"""


# The file alone, so a file that stopped being written can't hide behind the browser's copy.
READ_FILE = READ_SAVE.replace("kept = JSON.parse(localStorage.getItem('rush/run.json'));", '')
RAW_FILE = READ_FILE.replace('!d._cleared', 'true')   # the "cleared" marker itself, too
assert len({READ_SAVE, READ_FILE, RAW_FILE}) == 3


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


# Where things sit on this 390x780 screen in service 1, and the still spots that show each one happened.
FRY, UNDO, FIRE, END = (150, 402), (318, 48), (81, 716), (309, 716)
FRY_SIGN, TICKET, CLOCK = (110, 346, 192, 370), (8, 168, 92, 184), (150, 22, 240, 48)


def tap_seen(page, xy, spot, timeout=20):
    """Tap, and come back the moment the screen shows it: no extra wait for the save to land."""
    look = lambda: np.asarray(Image.open(io.BytesIO(page.screenshot())).convert('RGB').crop(spot), dtype=np.int16)
    before = look()
    assert np.abs(look() - before).mean() < 1, f'{spot} is moving on its own'
    page.touchscreen.tap(*xy)
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        if np.abs(look() - before).mean() > 2.5:
            return
    page.screenshot(path=str(shots / 'failure.png'))
    raise AssertionError(f'Tap at {xy} never showed in {spot}')


def status_line(page):
    """The strip above the buttons (StatusLine), read as text."""
    img = Image.open(io.BytesIO(page.screenshot())).convert('L').crop((0, 660, 390, 690))
    img = ImageOps.invert(ImageOps.autocontrast(img)).resize((1170, 90))
    data = io.BytesIO()
    img.save(data, format='PNG')
    return subprocess.run(['tesseract', 'stdin', 'stdout', '--psm', '6'], input=data.getvalue(),
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True).stdout.decode().upper()


def cold_close(ctx, page):
    """The tab closes with no warning to the game; a new one opens on the same storage."""
    page.close(run_before_unload=False)
    page = ctx.new_page()
    page.goto(URL, wait_until='load')
    return page


def save_matching(page, predicate, timeout=40, read=READ_SAVE):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        saved = page.evaluate(read)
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
        complaints = []   # the browser's copy of user:// to disk must never fail (Vig, build 184)
        ctx.on('console', lambda m: complaints.append(m.text) if 'IDB' in m.text else None)
        page = ctx.new_page()
        page.goto(URL, wait_until='load')
        find(page, r'^SKIP$', tap=True)
        find(page, r'^NEW GAME$', tap=True)
        find(page, r'^END TURN', tap=True)
        find(page, r'^PAUSE$', tap=True)
        find(page, r'^RESUME$')
        old = save_matching(page, lambda s: s.get('kitchen', {}).get('turn', 0) > 0)
        save_matching(page, lambda s: s['_n'] >= old['_n'] > 1, read=READ_FILE)   # replaced, not just first written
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
        # Cold closes (Vig, builds 181-182): the tab goes the moment the screen shows the move, with no PAUSE and
        # no wait for the save. The reopened game must hold exactly what the player saw.
        find(page, r'^RESUME$', tap=True)
        find(page, r'^END TURN')
        for name, xy, spot, right in [
            ('walk', FRY, FRY_SIGN, lambda s: s['kitchen']['crew'][0]['at'] == 1 and s['undo'] and not s['undo_used']),
            ('undo', UNDO, FRY_SIGN, lambda s: s['kitchen']['crew'][0]['at'] == 0 and s['undo_used']),
            ('fire', FIRE, TICKET, lambda s: s['kitchen']['pans'][0].get('dish') and s['kitchen']['crew'][0]['ap'] == 2),
            ('end_turn', END, CLOCK, lambda s: s['kitchen']['turn'] == 1 and s['kitchen']['pans'][0].get('dish') and not s['undo_used']),
        ]:
            tap_seen(page, xy, spot)
            page = cold_close(ctx, page)
            kept = save_matching(page, lambda s: 'kitchen' in s, timeout=5)
            assert right(kept), f'{name} was lost: {kept}'
            find(page, r'^CONTINUE.*MONDAY')
            save_matching(page, lambda s: s['_n'] >= kept['_n'], read=READ_FILE)   # the new page caught the file up
            find(page, r'^CONTINUE.*MONDAY', tap=True)
            find(page, r'^END TURN')
            shot(page, f'cold_close_{name}')
            print(f'COLD CLOSE {name.upper()} kept')
        print('WEB COLD CLOSE PASS')
        # Two tabs on the same night (Codex/Vig, build 183): the one left behind must not save over the newer one.
        behind, page = page, ctx.new_page()
        page.goto(URL, wait_until='load')
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        find(page, r'^END TURN')
        page.touchscreen.tap(*END)
        newer = save_matching(page, lambda s: s.get('kitchen', {}).get('turn') == 2)
        behind.bring_to_front()
        behind.wait_for_timeout(1000)
        if any(re.search(r'^RESUME$', text) for text, _ in lines(behind)):   # losing focus may have paused it
            find(behind, r'^RESUME$', tap=True)
        find(behind, r'^END TURN')
        tap_seen(behind, END, CLOCK)
        behind.wait_for_timeout(2000)
        shot(behind, 'stale_tab')
        said = status_line(behind)
        assert 'ANOTHER TAB' in said, f'the stale tab never said why: {said!r}'
        after = behind.evaluate(READ_SAVE)
        assert (after['_n'], after['_by']) == (newer['_n'], newer['_by']), f'the stale tab saved over the newer one: {after}'
        page.bring_to_front()
        page.reload(wait_until='load')
        find(page, r'^CONTINUE.*MONDAY', tap=True)
        find(page, r'^END TURN')
        kept = save_matching(page, lambda s: s['_n'] > newer['_n'])
        assert kept['kitchen']['turn'] == 2, f'the newer night changed: {kept}'
        print('WEB TWO TABS PASS')
        # GAME OVER (Vig, build 186): the file must learn the night is gone too, with the page open and after a close.
        behind.close()
        for i in range(60):
            page.touchscreen.tap(*END)
            page.wait_for_timeout(600)
            if i % 6 == 5 and any(re.search(r'^RETRY', text) for text, _ in lines(page)):
                break
        find(page, r'^RETRY')
        shot(page, 'game_over')
        save_matching(page, lambda s: s.get('_cleared'), read=RAW_FILE)
        page = cold_close(ctx, page)
        find(page, r'^NEW GAME$')
        assert not any(re.search(r'^CONTINUE', text) for text, _ in lines(page)), 'a lost night came back'
        page.evaluate("localStorage.removeItem('rush/run.json')")
        page.reload(wait_until='load')
        find(page, r'^NEW GAME$')
        shot(page, 'lost_night_file_only')
        assert not any(re.search(r'^CONTINUE', text) for text, _ in lines(page)), 'the file alone brought a lost night back'
        print('WEB GAME OVER PASS')
        browser.close()
        assert not complaints, f'saving to disk failed: {complaints}'
        print('WEB SAVE RELOAD CONTINUE DISCARD PASS')
