# assets/lib: art pulled from the Foxboard library

Pinned, hash-checked copies from the studio library (Foxboard `library/`, private). Never edit these
files: re-hash them against `ASSETS.lock` with `tools/pull_assets.py --verify --ref <pin>` (CI step pending Duff's OK on build.yml).

- Pin: Foxboard `main` @ `9081cca15dba5ee14fc73d29cdea3e358eb0a62e` (PR #25 merge).
- Tool: `tools/pull_assets.py`, byte-identical to godot-game-starter main @ `eb901f18`
  (sha256 `b044f334…986e`).
- What: 15 kitchen props + their shared texture (`rush_kitchen.want`), placed in `scenes/lib_props.tscn`
  (DEV MENU -> LIBRARY PROPS). All `placeholder` (prototype only), all CC0-1.0: Kenney Food Kit 2.0 and
  Kenney Furniture Kit 2.0 (source cards in Foxboard `library/sources/`). Credit is optional for CC0.
- Budget: `size_budget.json` (2 MB, 12,000 gameplay tris for library pulls).

Re-pull (a session, never CI; needs read access to Foxboard):
```
python3 tools/pull_assets.py --library https://github.com/duffpowell-commits/foxboard \
  --ref 9081cca15dba5ee14fc73d29cdea3e358eb0a62e --want assets/lib/rush_kitchen.want \
  --dest assets/lib --allow-placeholder --budget size_budget.json
```
