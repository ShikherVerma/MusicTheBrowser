#!/usr/bin/env python3
# Copyright (c) 2026 The Brave Authors. All rights reserved.
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.

"""Remove piracy-site names from Music Browser's bundled WebKit block list.

App Review (2.5.19) matched piracy-ecosystem names in the binary. The bundled
`block-ads.json` scopes some ad rules to piracy sites. Those site-specific rules
are dropped; every generic ad rule is kept unchanged and in order.

- A rule whose url-filter names a flagged site is dropped.
- Flagged sites are removed from if-domain; a rule left with an empty if-domain
  is dropped (an empty list is invalid and must never turn into a global rule).
- Flagged sites are removed from unless-domain; an empty list is deleted.

Run in place: filter_content_blocker.py block-ads.json block-ads.json
"""

import argparse
import json
from pathlib import Path


EXCLUDED_FRAGMENTS = (
    "manga",
    "hentai",
    "anime",
    "aniwave",
    "goojara",
    "pirat",
    "torrent",
    "movies",
    "filmy",
    "yify",
)


def flagged(text):
    text = text.lower()
    return any(fragment in text for fragment in EXCLUDED_FRAGMENTS)


def filter_rules(rules):
    kept = []
    for rule in rules:
        trigger = dict(rule["trigger"])
        if flagged(trigger.get("url-filter", "")):
            continue
        if "if-domain" in trigger:
            domains = [d for d in trigger["if-domain"] if not flagged(d)]
            if not domains:
                continue
            trigger["if-domain"] = domains
        if "unless-domain" in trigger:
            domains = [d for d in trigger["unless-domain"] if not flagged(d)]
            if domains:
                trigger["unless-domain"] = domains
            else:
                del trigger["unless-domain"]
        kept.append({**rule, "trigger": trigger})
    return kept


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    rules = json.loads(args.input.read_text(encoding="utf-8"))
    out = filter_rules(rules)
    args.output.write_text(
        json.dumps(out, separators=(",", ":"), ensure_ascii=False) + "\n",
        encoding="utf-8")
    print(f"kept {len(out)} of {len(rules)} rules")


if __name__ == "__main__":
    main()
