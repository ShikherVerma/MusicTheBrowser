# Copyright 2026 The Music Browser Authors. MPL-2.0.
"""Music Browser: Chromium's and Brave's Android texts say our name.

build/android/gyp/prepare_resources.py hands every zip of texts through in_strings() before it is
compiled. Their translations are found by the English words, so the sources can't be changed.
"""

import atexit
import json
import os
import re
import tempfile
import zipfile

_NAMES = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                      'android', 'fair_strings')
_ENGLISH = 'Fair Music Browser'
# Chromium has these by region; our folder is the language's.
_REGIONS = {'es-rUS': 'es', 'fr-rCA': 'fr', 'zh-rHK': 'zh-rTW', 'pt': 'pt-rPT'}
_TEXTS = re.compile(r'values(?:-([a-z]{2,3}(?:-r[A-Z]{2})?))?(?:-[A-Z]+)?/[^/]+\.xml')
# Not a part of an address or of another word, nor the name of a thing Brave runs.
_BRAVE = re.compile(
    r'(?<![\w./@-])Brave(?![\w/@-]|\.\w|\s+(?:Ads|Firewall|Leo|News|Origin|Premium|Rewards|Search|'
    r'Shields|Software|Sync|Talk|VPN|Wallet)\b)')


def _name(folder):
    path = os.path.join(_NAMES, f'{_REGIONS.get(folder, folder)}.json')
    if not folder or not os.path.exists(path):
        return _ENGLISH
    with open(path, encoding='utf-8') as f:
        return json.load(f).get('app_name', _ENGLISH)


def in_text(xml, folder):
    name = _name(folder).replace('&', '&amp;').replace('<', '&lt;').replace("'", "\\'")
    return _BRAVE.sub(lambda _: name, xml)


def in_strings(zip_path):
    """Returns `zip_path`, or a changed copy that lives as long as this process."""
    changed = {}
    with zipfile.ZipFile(zip_path) as source:
        entries = source.infolist()
        for entry in entries:
            texts = _TEXTS.fullmatch(entry.filename)
            if not texts:
                continue
            xml = source.read(entry).decode('utf-8')
            named = in_text(xml, texts[1])
            if named != xml:
                changed[entry.filename] = named
        if not changed:
            return zip_path
        handle, copy = tempfile.mkstemp(suffix='.zip')
        os.close(handle)
        atexit.register(os.unlink, copy)
        with zipfile.ZipFile(copy, 'w') as target:
            for entry in entries:
                target.writestr(entry, changed.get(entry.filename) or source.read(entry))
    return copy
