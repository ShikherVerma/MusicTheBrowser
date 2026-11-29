#!/usr/bin/env python3
# Copyright (c) 2026 The Brave Authors. All rights reserved.
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.

"""Remove the review-flagged names from iOS's compiled spoof-check data only.

This is a build-time data filter, not a browsing restriction. Keep the rest of
Chromium's spoof protection, ordering, comments and top-bucket marker intact.
The skeleton file's last CSV column is the original (not confusable) domain.
"""

import argparse
from pathlib import Path


EXCLUDED_DOMAIN_FRAGMENTS = ("manga", "hentai", "aniwave", "goojara")


def filter_domains(text):
    def keep(line):
        if not line.strip() or line.lstrip().startswith("#"):
            return True
        domain = line.rsplit(",", 1)[-1].strip().lower()
        return not any(name in domain for name in EXCLUDED_DOMAIN_FRAGMENTS)

    return "".join(line for line in text.splitlines(keepends=True) if keep(line))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(filter_domains(args.input.read_text(encoding="utf-8")), encoding="utf-8")


if __name__ == "__main__":
    main()
