#!/usr/bin/env python3
"""Little commons in demora (docs/release-2.2.0.md §1): the "also by little
commons" list is built in, links to plain web pages, leaves demora out, sits
last on You, and its words are translated in every table. Source checks only.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / 'Latch/LittleCommonsNews.swift').read_text()
apps = re.findall(r'LittleCommonsApp\(name: "([^"]+)", descriptionKey: "([^"]+)", page: "([^"]+)",\s+logo: "([^"]+)"(?:, isSquare: false)?\)', source)
assert [(a[0], a[2]) for a in apps] == [('dian', 'dian'), ('abcdash', 'abcdash'), ('dot remote', 'dot-remote')], apps
links = set(re.findall(r'https?://[^"\s]+', source))
assert links == {'https://littlecommons.org/', 'https://github.com/littlecommons/demora-app'}, ('plain addresses, no codes', links)
assert 'mailto:demora@littlecommons.org' in source and 'AppVersion.privacyURL' in source
assert 'appendingPathComponent(page, isDirectory: true)' in source, 'pages end in a slash'
for word in ('URLSession', 'AsyncImage', 'WKWebView', 'apps.apple.com', 'utm_', 'URLQueryItem'):
    assert word not in source, ('built in, not tracked', word)
for app in apps:
    images = list((ROOT / f'Latch/Assets.xcassets/{app[3]}.imageset').glob('*.png'))
    assert len(images) == 1, ('its logo is in the app', app[0])
section = source.split('struct LittleCommonsSection: View {', 1)[1]
assert '.accessibilityLabel(app.name + ", " + tr(app.descriptionKey))' in section
assert '.accessibilityLabel(name)' in section and '.accessibilityShowsLargeContentViewer {' in section, 'the icons have names'
intro = (ROOT / 'Latch/LittleCommonsIntro.swift').read_text()
assert 'nonisolated struct LittleCommonsBird: Shape' in intro, 'the shared drawing'
you = (ROOT / 'Latch/YouView.swift').read_text()
assert re.search(r'LittleCommonsSection\(\)\n\s+footer\n', you) and you.count('LittleCommonsSection()') == 1, 'bottom of You'

keys = ['also by little commons', 'little commons website', 'Contact us', 'Source code'] + [a[1] for a in apps]
tables = sorted((ROOT / 'Shared').glob('Localization+*.swift')) + [ROOT / 'Shared/Localization.swift']
missing = []
for table in tables:
    text = table.read_text()
    for key in keys:
        found = re.findall(r'^    "' + re.escape(key) + r'": "((?:[^"\\]|\\.)+)"', text, re.M)
        if len(found) != 1 or (found[0] == key and key != 'Source code'):
            missing.append((table.stem, key))
assert len(tables) == 43 and not missing, ('translated once in every table', missing[:5], len(missing))
print(f'little commons: {len(apps)} apps, plain links, {len(keys)} strings in {len(tables)} tables')
