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
assert [(a[0], a[2]) for a in apps] == [('roce', 'roce'), ('ladera', 'ladera'), ('dian', 'dian'), ('abcdash', 'abcdash'), ('dot remote', 'dot-remote'), ('so la', 'so-la'), ('pinza', 'pinza')], apps
links = set(re.findall(r'https?://[^"\s]+', source))
assert links == {'https://littlecommons.org/', 'https://github.com/littlecommons/demora-app'}, ('plain addresses, no codes', links)
assert 'mailto:hello@littlecommons.org?subject=demora' in source and 'AppVersion.privacyURL' in source
assert 'appendingPathComponent(page, isDirectory: true)' in source, 'pages end in a slash'
for word in ('URLSession', 'AsyncImage', 'WKWebView', 'apps.apple.com', 'utm_', 'URLQueryItem'):
    assert word not in source, ('built in, not tracked', word)
for app in apps:
    images = list((ROOT / f'Latch/Assets.xcassets/{app[3]}.imageset').glob('*.png'))
    assert len(images) == (2 if app[0] in ('ladera', 'pinza') else 1), ('its logo is in the app', app[0])
    listed = (ROOT / f'Latch/Assets.xcassets/{app[3]}.imageset/Contents.json').read_text()
    assert all(f'"{image.name}"' in listed for image in images), ('its logo is listed', app[0])
section = source.split('struct LittleCommonsSection: View {', 1)[1]
assert '.accessibilityLabel(app.name + ", " + tr(app.descriptionKey))' in section
assert '.accessibilityLabel(name)' in section and '.accessibilityShowsLargeContentViewer {' in section, 'the icons have names'
intro = (ROOT / 'Latch/LittleCommonsIntro.swift').read_text()
assert 'nonisolated struct LittleCommonsBird: Shape' in intro, 'the shared drawing'
you = (ROOT / 'Latch/YouView.swift').read_text()
assert re.search(r'LittleCommonsSection\(\)\n\s+footer\n', you) and you.count('LittleCommonsSection()') == 1, 'bottom of You'

# --- The credit: Today's top corner only, quiet, and read out even as a bird ---
credit = source.split('struct LittleCommonsCredit: View {', 1)[1].split('// MARK:', 1)[0]
assert 'ViewThatFits(in: .horizontal)' in credit and '.accessibilityLabel(tr("by little commons"))' in credit
assert '.dynamicTypeSize(...DynamicTypeSize.xxLarge)' in credit and 'ScaledMetric' not in credit, \
    'the bird scales inside the size limit, not outside it'
assert 'Link(' not in credit and 'Button(' not in credit, 'not a button beside the bell'
used = [p.name for p in (ROOT / 'Latch').glob('*.swift') if 'LittleCommonsCredit()' in p.read_text()]
assert used == ['TodayView.swift'], ('main screen only', used)

# --- The opening: the shared file as it is, only on a plain fresh launch ---
import plistlib
app = (ROOT / 'Latch/LatchApp.swift').read_text()
assert app.count('.littleCommonsIntro(isEnabled: playsOpening) { openingEnded = true }') == 1
assert app.index('playsOpening = false') > app.index('.onOpenURL { url in'), 'a link skips it'
assert '.modifier(LittleCommonsFirstOpen(ready: openingEnded))' in app
assert 'guard ready, LittleCommonsNews.isDue' in source, 'the news waits for the opening'
delegate = (ROOT / 'Latch/AppDelegate.swift').read_text()
assert 'options.notificationResponse != nil || !options.urlContexts.isEmpty' in delegate
assert intro.count('private static var played') == 1 and 'played = false' not in intro, 'never again on return'
info = plistlib.loads((ROOT / 'Latch/Info.plist').read_bytes())
assert info['UILaunchScreen'] == {'UIColorName': 'LaunchPaper'} and (ROOT / 'Latch/Assets.xcassets/LaunchPaper.colorset/Contents.json').exists()

keys = ['by little commons', 'also by little commons', 'little commons website', 'Contact us', 'Source code'] + [a[1] for a in apps]
tables = sorted((ROOT / 'Shared').glob('Localization+*.swift')) + [ROOT / 'Shared/Localization.swift']
missing = []
for table in tables:
    text = table.read_text()
    for key in keys:
        found = re.findall(r'^    "' + re.escape(key) + r'": "((?:[^"\\]|\\.)+)"', text, re.M)
        if len(found) != 1 or (found[0] == key and key != 'Source code'):
            missing.append((table.stem, key))
assert len(tables) == 43 and not missing, ('translated once in every table', missing[:5], len(missing))
# --- One shared address: hello@, with demora in the subject of every mail link ---
code = [p for d in ('Latch', 'Shared', 'LatchReport', 'LatchMonitor', 'LatchWidgets', 'LatchShieldUI') for p in (ROOT / d).rglob('*')
        if p.suffix in ('.swift', '.xcstrings', '.plist')]
written = {p: p.read_text(errors='ignore') for p in code}
addresses = {(m, p.name) for p, text in written.items() for m in re.findall(r'[A-Za-z0-9][A-Za-z0-9.+-]*@(?:littlecommons\.org|getdemora\.app)', text)}
assert {a for a, _ in addresses} == {'hello@littlecommons.org'}, ('no other address', sorted(a for a in addresses if a[0] != 'hello@littlecommons.org')[:5])
mails = [m for text in written.values() for m in re.findall(r'"mailto:([^"]*)"', text)]
assert len(mails) == 5 and all(m.startswith('hello@littlecommons.org?subject=demora') for m in mails), mails
# The address is part of two translation keys: the key the app asks for must be in every table.
asked = {k for text in (written[ROOT / 'Latch' / f] for f in ('LatchApp.swift', 'OnboardingView.swift', 'SettingsView.swift'))
         for k in re.findall(r'tr\("([^"]*hello@littlecommons\.org[^"]*)"\)', text)}
assert len(asked) == 2, asked
for table in tables:
    for key in asked:
        found = re.findall(r'^    "' + re.escape(key) + r'": "((?:[^"\\]|\\.)+)"', written[table], re.M)
        assert len(found) == 1 and found[0].count('hello@littlecommons.org') == 1 and found[0] != key, (table.stem, key[:30])

print(f'little commons: {len(apps)} apps, plain links, {len(keys)} strings in {len(tables)} tables')
