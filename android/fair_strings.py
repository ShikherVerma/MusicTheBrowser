#!/usr/bin/env python3
# Copyright 2026 The Music Browser Authors. MPL-2.0.
"""Music Browser: our own words in every language the iPhone app has.

  fair_strings.py make    writes java/res_fair/values-*/fair_strings.xml and their lines in BUILD.gn
  fair_strings.py check   writes nothing; fails when a file is out of date or a translation is damaged

English is java/res_fair/values/fair_strings.xml, written by hand. A name in it is the iPhone app's
key ("FairMusic.home.tile.classicalGuitar" is fair_home_tile_classical_guitar), so a translation is
the iPhone app's own. What the iPhone app doesn't have, or says about Apple, is in
fair_strings/<folder>.json, which wins. A name that is missing in a language is an error.
"""

import html
import json
import pathlib
import re
import sys
import xml.dom.minidom

HERE = pathlib.Path(__file__).resolve().parent
RES = HERE / 'java/res_fair'
OWN = HERE / 'fair_strings'
IOS = HERE.parent / 'ios/brave-ios/Sources'
IOS_TABLES = (
    'Brave/FairMusicLocalization/{}.lproj/FairMusic.strings',
    'DesignSystem/FairMusicLocalization/{}.lproj/FairMusic.strings',
    'PlaylistUI/Resources/{}.lproj/Localizable.strings',
)

# The iPhone app's folder: Android's.
LANGUAGES = {
    'ar': 'ar', 'bg': 'bg', 'bs': 'bs', 'ca': 'ca', 'cs': 'cs', 'da': 'da', 'de': 'de',
    'el': 'el', 'es': 'es', 'fi': 'fi', 'fr': 'fr', 'gsw': 'gsw', 'he': 'iw', 'hi': 'hi',
    'hr': 'hr', 'hu': 'hu', 'id': 'in', 'it': 'it', 'ja': 'ja', 'ko': 'ko', 'ms': 'ms',
    'nb': 'nb', 'nl': 'nl', 'pl': 'pl', 'pt': 'pt-rPT', 'pt-BR': 'pt-rBR', 'ro': 'ro',
    'ru': 'ru', 'sk': 'sk', 'sl': 'sl', 'sr-Cyrl': 'sr', 'sv': 'sv', 'th': 'th', 'tr': 'tr',
    'uk': 'uk', 'vi': 'vi', 'zh': 'zh-rCN', 'zh-TW': 'zh-rTW',
}

# Copies of "id" and "ko" that the iPhone app needs under a second name.
IOS_ONLY = {'en', 'id-ID', 'ko-KR'}

# Chromium's places that show our words, with the iPhone key they say.
CHROMIUM = {
    'omnibox_empty_hint': 'address.placeholder',
    'omnibox_empty_hint_with_dse_name': 'address.placeholder',
}

# Chromium has these languages by region too, and there its own words would win over ours.
REGIONS = {'en-rGB': 'en', 'es-rUS': 'es', 'fr-rCA': 'fr', 'zh-rHK': 'zh-TW'}

# Only the plural forms a language has (CLDR).
PLURALS = {
    'ar': 'zero one two few many other', 'iw': 'one two other', 'sl': 'one two few other',
    'ru': 'one few many other', 'uk': 'one few many other', 'pl': 'one few many other',
    'cs': 'one few many other', 'sk': 'one few many other', 'ro': 'one few other',
    'sr': 'one few other', 'hr': 'one few other', 'bs': 'one few other',
    'fr': 'one many other', 'es': 'one many other', 'it': 'one many other',
    'pt-rPT': 'one many other', 'pt-rBR': 'one many other', 'ca': 'one many other',
    'ja': 'other', 'ko': 'other', 'th': 'other', 'vi': 'other', 'in': 'other', 'ms': 'other',
    'zh-rCN': 'other', 'zh-rTW': 'other',
}

PLACEHOLDER = re.compile(r'%\d+\$s')


def android_name(key):
    return 'fair_' + re.sub(r'(?<=[a-z])(?=[A-Z])', '_', key).replace('.', '_').lower()


def ios_words(folder):
    words = {}
    for table in IOS_TABLES:
        text = (IOS / table.format(folder)).read_text(encoding='utf-8')
        for key, value in re.findall(
                r'^"FairMusic\.([\w.]+)"\s*=\s*"((?:[^"\\]|\\.)*)";', text, re.M):
            count = iter(range(1, 10))
            value = re.sub(r'%(\d+)\$@', r'%\1$s', value)
            value = re.sub('%@', lambda _: '%%%d$s' % next(count), value)
            words[key] = value.replace('\\"', '"').replace('\\n', '\n')
    return words


def english():
    """name: (its words or {quantity: words}, its attributes), in the file's order."""
    document = xml.dom.minidom.parse(str(RES / 'values/fair_strings.xml'))
    names = {}
    for node in document.documentElement.childNodes:
        if node.nodeType != node.ELEMENT_NODE:
            continue
        if node.getAttribute('translatable') == 'false':
            continue
        if node.tagName == 'plurals':
            words = {i.getAttribute('quantity'): i.firstChild.data
                     for i in node.getElementsByTagName('item')}
        else:
            words = node.firstChild.data
        names[node.getAttribute('name')] = words, node.getAttribute('formatted')
    return names


def escaped(words):
    words = html.escape(words, quote=False).replace("'", "\\'").replace('"', '\\"')
    return '\\' + words if words[0] in '@?' else words


def problems(where, name, english_words, words):
    if isinstance(english_words, dict) != isinstance(words, dict):
        yield f'{where} {name}: plural forms in one language only'
        return
    if isinstance(words, dict):
        wanted = PLURALS.get(where, 'one other').split()
        if list(words) != wanted:
            yield f'{where} {name}: has the forms {list(words)}, needs {wanted}'
        # "One song" and "two songs" can be words.
        exact = {q: w for q, w in words.items() if q not in ('one', 'two')}
        pairs = [(english_words['other'], w) for w in exact.values()]
    else:
        pairs = [(english_words, words)]
    for english_form, form in pairs:
        if sorted(PLACEHOLDER.findall(english_form)) != sorted(PLACEHOLDER.findall(form)):
            yield f'{where} {name}: other placeholders than English: {form}'
        if form != form.strip() or '%@' in form or re.search(r'%(?!\d+\$s)', form):
            yield f'{where} {name}: damaged: {form!r}'
        if re.search(r'(?<![a-z])(apple|app store|iphone|ipad)', form, re.I):
            yield f'{where} {name}: names Apple: {form}'


def file_of(folder, names, found):
    ios = ios_words(folder)
    by_name = {android_name(key): words for key, words in ios.items()}
    by_name.update({name: ios[key] for name, key in CHROMIUM.items() if key in ios})
    where = LANGUAGES[folder]
    by_name.update(json.loads((OWN / f'{where}.json').read_text(encoding='utf-8')))
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        '<!-- Made by android/fair_strings.py from the iPhone app\'s words and fair_strings/'
        f'{where}.json. Don\'t edit. -->',
        '<resources>',
    ]
    for name, (english_words, formatted) in names.items():
        words = by_name.get(name)
        if not words:
            found.append(f'{where} {name}: missing')
            continue
        found += problems(where, name, english_words, words)
        if isinstance(words, dict):
            lines.append(f'    <plurals name="{name}">')
            lines += [f'        <item quantity="{quantity}">{escaped(form)}</item>'
                      for quantity, form in words.items()]
            lines.append('    </plurals>')
        else:
            attribute = f' formatted="{formatted}"' if formatted else ''
            lines.append(f'    <string name="{name}"{attribute}>{escaped(words)}</string>')
    return '\n'.join([*lines, '</resources>', ''])


def region_file(folder):
    ios = ios_words(folder)
    lines = [f'    <string name="{name}" formatted="false">{escaped(ios[key])}</string>'
             for name, key in CHROMIUM.items()]
    return '\n'.join([
        '<?xml version="1.0" encoding="utf-8"?>',
        '<!-- Made by android/fair_strings.py. Don\'t edit. -->',
        '<resources>', *lines, '</resources>', ''])


def main():
    is_check = sys.argv[1:] == ['check']
    if not is_check and sys.argv[1:] != ['make']:
        sys.exit(__doc__)
    found = []
    folders = {p.name[:-len('.lproj')] for p in (IOS / 'PlaylistUI/Resources').glob('*.lproj')}
    for folder in sorted(folders ^ (set(LANGUAGES) | IOS_ONLY)):
        found.append(f'{folder}: the iPhone app and this script have other languages')

    names = english()
    files = {RES / f'values-{LANGUAGES[f]}/fair_strings.xml': file_of(f, names, found)
             for f in LANGUAGES}

    files.update({RES / f'values-{region}/fair_strings.xml': region_file(folder)
                  for region, folder in REGIONS.items()})

    build = HERE / 'BUILD.gn'
    text = build.read_text(encoding='utf-8')
    line = '      "java/res_fair/values-{}/fair_strings.xml",\n'
    bare = re.sub(line.format(r'[\w-]+').replace('.', r'\.'), '', text)
    after = '      "java/res_fair/values-night/fair_sleeve.xml",\n'
    if bare.count(after) != 1:
        sys.exit('BUILD.gn: no place for the languages')
    files[build] = bare.replace(
        after, after + ''.join(line.format(l) for l in sorted([*LANGUAGES.values(), *REGIONS])))

    # The language list of Settings, in Chromium's codes ("no" is a second one for "nb").
    java = (HERE / 'java/org/chromium/chrome/browser/playlist/FairLanguage.java').read_text()
    ours = set(re.findall(r'"(\w+)"', java[java.index('OURS ='):java.index('));')]))
    if ours != {f.split('-')[0] for f in LANGUAGES} | {'en', 'no'}:
        found.append('FairLanguage.OURS: other languages than here')

    for path, wanted in files.items():
        if is_check:
            if not path.exists() or path.read_text(encoding='utf-8') != wanted:
                found.append(f'{path.relative_to(HERE)}: out of date, run "fair_strings.py make"')
        elif not found:
            path.parent.mkdir(exist_ok=True)
            path.write_text(wanted, encoding='utf-8')
    if found:
        sys.exit('\n'.join(found))
    print(f'{len(LANGUAGES)} languages and English, {len(names)} texts each')


if __name__ == '__main__':
    main()
