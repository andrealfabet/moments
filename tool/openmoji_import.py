"""Imports the OpenMoji library into assets/openmoji/ (spec 013).

Usage (run from the repo root, Python 3.10+):
    python -I tool/openmoji_import.py <openmoji.json> <svg-color-dir> <version>

Inputs come from an OpenMoji release (https://github.com/hfg-gmuend/openmoji):
  - data/openmoji.json           (metadata)
  - openmoji-svg-color.zip       (unzipped folder of <HEXCODE>.svg)

Outputs:
  - assets/openmoji/<HEXCODE>.svg  every emoji, whitespace/comments stripped
  - assets/openmoji/index.json     compact index for the sticker picker
  - assets/openmoji/LICENSE.txt    attribution + license (CC BY-SA 4.0)

Index format:
  {"v": version,
   "groups": [group ids in picker order],
   "items": [[hexcode, annotation, groupIndex, "search tags"], ...],   # base emoji only
   "variants": {baseHexcode: [variantHexcode, ...]}}                    # skin tones
"""
import json
import os
import re
import sys

# Picker categories. Both OpenMoji extras groups are merged into "extras";
# "component" (skin-tone swatches, hair parts) is not offered as stickers.
GROUPS = [
    ('smileys', ['smileys-emotion']),
    ('people', ['people-body']),
    ('animals', ['animals-nature']),
    ('food', ['food-drink']),
    ('travel', ['travel-places']),
    ('activities', ['activities']),
    ('objects', ['objects']),
    ('symbols', ['symbols']),
    ('flags', ['flags']),
    ('extras', ['extras-openmoji', 'extras-unicode']),
]
GROUP_INDEX = {src: i for i, (_, srcs) in enumerate(GROUPS) for src in srcs}

LICENSE = """OpenMoji — the open-source emoji and icon project
https://openmoji.org

All emoji stickers in moments are designed by OpenMoji.
License: Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0)
https://creativecommons.org/licenses/by-sa/4.0/

The SVG files in this folder are unmodified in appearance; only whitespace and
comments were removed to reduce size.
"""


def minify(svg: str) -> str:
    svg = re.sub(r'<\?xml[^>]*>', '', svg)
    svg = re.sub(r'<!--.*?-->', '', svg, flags=re.S)
    svg = re.sub(r'>\s+<', '><', svg)
    return re.sub(r'\s{2,}', ' ', svg).strip()


def order_key(e):
    try:
        return int(e.get('order') or 10**9)
    except ValueError:
        return 10**9


def main(meta_path, svg_dir, version):
    out = os.path.join('assets', 'openmoji')
    os.makedirs(out, exist_ok=True)
    data = json.load(open(meta_path, encoding='utf-8'))

    copied = 0
    for name in os.listdir(svg_dir):
        if not name.lower().endswith('.svg'):
            continue
        with open(os.path.join(svg_dir, name), encoding='utf-8') as f:
            svg = minify(f.read())
        with open(os.path.join(out, name), 'w', encoding='utf-8', newline='\n') as f:
            f.write(svg)
        copied += 1

    items, variants = [], {}
    for e in sorted(data, key=lambda e: (GROUP_INDEX.get(e['group'], 99), order_key(e))):
        if e['group'] not in GROUP_INDEX:
            continue
        hexcode = e['hexcode']
        if not os.path.exists(os.path.join(out, hexcode + '.svg')):
            continue
        if e.get('skintone'):
            base = e.get('skintone_base_hexcode') or ''
            if base:
                variants.setdefault(base, []).append(hexcode)
            continue
        tags = ' '.join(t for t in (e.get('tags', ''), e.get('openmoji_tags', '')) if t)
        tags = re.sub(r'\s*,\s*', ' ', tags).strip().lower()
        items.append([hexcode, e.get('annotation', ''), GROUP_INDEX[e['group']], tags])

    index = {'v': version, 'groups': [g for g, _ in GROUPS], 'items': items, 'variants': variants}
    with open(os.path.join(out, 'index.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump(index, f, ensure_ascii=False, separators=(',', ':'))
    with open(os.path.join(out, 'LICENSE.txt'), 'w', encoding='utf-8', newline='\n') as f:
        f.write(LICENSE)
    print(f'svg files: {copied}, base items: {len(items)}, '
          f'variant groups: {len(variants)}, variants: {sum(len(v) for v in variants.values())}')


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
