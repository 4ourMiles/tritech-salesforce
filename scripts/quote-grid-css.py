#!/usr/bin/env python3
"""Regenerates lwc/quoteCostGrid/quoteCostGrid.css from the CSS text in markup.js (ids become [id="..."] because LWC style sheets do not allow # selectors)."""
import json, re
d = 'force-app/main/default/lwc/quoteCostGrid/'
m = open(d + 'markup.js').read()
css = json.loads(re.search(r'export const CSS = (".*?");\n\nexport const SKELETON', m, re.S).group(1))
out = []
for line in css.split('\n'):
    if '{' in line and not line.startswith('@'):
        head, body = line.split('{', 1)
        line = re.sub(r'#([A-Za-z][\w-]*)', r'[id="\1"]', head) + '{' + body
    elif line.startswith('@media'):
        line = re.sub(r'(\.qg )#([A-Za-z][\w-]*)', r'\1[id="\2"]', line)
    out.append(line)
open(d + 'quoteCostGrid.css', 'w').write('/* The same rules are also injected with the grid (see markup.js), so they reach the manually drawn rows in every Lightning runtime.\n   Edit markup.js, then run scripts/quote-grid-css.py. Ids are written as [id="..."] because LWC style sheets do not allow # selectors. */\n.host {\n    position: relative;\n    min-height: 12rem;\n}\n' + '\n'.join(out) + '\n')
