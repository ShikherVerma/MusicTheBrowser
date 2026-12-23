# Copyright 2026 The Music Browser Authors. MPL-2.0.
"""Music Browser: Chromium's and Brave's Android texts say our name.

build/android/gyp/prepare_resources.py hands every zip of texts through in_strings() before it is
compiled, and tools/grit/pak_util.py every pack of the engine's own texts through in_pak(). Their
translations are found by the English words, so the sources can't be changed.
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
# Not a part of an address or of another word, nor the name of a thing Brave runs. Only Latin letters
# make a word longer: Japanese writes on without a space, and "$1" can stand before it.
_BRAVE = re.compile(
    r'(?<![A-Za-z_./@-])Brave(?![A-Za-z0-9_/@]|\.[A-Za-z0-9]|[\s\u00a0-]+(?:Ads|Firewall|Leo|News|'
    r'Origin|Premium|Rewards|Search|Shields|Software|Sync|Talk|VPN|Wallet)\b)')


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


# The engine's name of a language, where Android's folder has another.
_PAKS = {'he': 'iw', 'id': 'in', 'es-419': 'es'}
_UTF8, _UTF16 = 1, 2


def in_pak(pak_path, output_path):
    """Changes the pack at `pak_path`, which becomes `output_path`, when it is a language's."""
    folder, name = os.path.split(output_path)
    if os.path.basename(folder) != 'locales' or not name.endswith('.pak'):
        return
    from grit.format import data_pack
    language = name[:-len('.pak')].split('_')[0]
    language = _PAKS.get(language) or re.sub(r'-([A-Z]{2})$', r'-r\1', language)
    pack = data_pack.ReadDataPack(pak_path)
    encoding = {_UTF8: 'utf-8', _UTF16: 'utf-16-le'}.get(pack.encoding)
    if not encoding:
        return
    app_name = _name(language)
    texts = {}
    for text_id, data in pack.resources.items():
        try:
            text = _BRAVE.sub(lambda _: app_name, data.decode(encoding))
        except UnicodeDecodeError:
            texts[text_id] = data
            continue
        texts[text_id] = text.encode(encoding)
    data_pack.WriteDataPack(texts, pak_path, pack.encoding)
