#!/usr/bin/env python3
# Copyright (c) 2026 The Brave Authors. All rights reserved.
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.

import json
import unittest
from pathlib import Path

from filter_content_blocker import flagged, filter_rules

BLOCK = {"type": "block"}
LIST = (Path(__file__).resolve().parents[1] / "brave-ios" / "Sources" / "Brave" /
        "WebFilters" / "ContentBlocker" / "Lists" / "block-ads.json")


def rule(**trigger):
    return {"action": BLOCK, "trigger": trigger}


class FilterContentBlockerTest(unittest.TestCase):
    def test_generic_rules_unchanged(self):
        rules = [rule(**{"url-filter": "&adstype="}), rule(**{"url-filter": "-ads\\.gif"})]
        self.assertEqual(filter_rules(rules), rules)

    def test_flagged_url_filter_dropped(self):
        rules = [rule(**{"url-filter": "^[^:]+:(//)?([^/]+\\.)?myreadingmanga\\.info/x"}),
                 rule(**{"url-filter": "ads"})]
        self.assertEqual(filter_rules(rules), [rule(**{"url-filter": "ads"})])

    def test_if_domain_pruned_and_empty_dropped(self):
        rules = [rule(**{"url-filter": "x", "if-domain": ["*kissmanga.com", "*example.com"]}),
                 rule(**{"url-filter": "y", "if-domain": ["*thepiratebay.org"]})]
        self.assertEqual(filter_rules(rules),
                         [rule(**{"url-filter": "x", "if-domain": ["*example.com"]})])

    def test_unless_domain_pruned_and_empty_removed(self):
        rules = [rule(**{"url-filter": "z", "unless-domain": ["*torrentgalaxy.to"]})]
        self.assertEqual(filter_rules(rules), [rule(**{"url-filter": "z"})])

    def test_input_not_mutated(self):
        rules = [rule(**{"url-filter": "x", "if-domain": ["*mangawt.com", "*a.com"]})]
        filter_rules(rules)
        self.assertEqual(rules[0]["trigger"]["if-domain"], ["*mangawt.com", "*a.com"])

    def test_shipped_list_is_clean(self):
        text = LIST.read_text(encoding="utf-8")
        rules = json.loads(text)
        self.assertGreater(len(rules), 5000)
        self.assertEqual(filter_rules(rules), rules)
        self.assertFalse(flagged(text))
        for r in rules:
            self.assertNotEqual(r["trigger"].get("if-domain", ["x"]), [])


if __name__ == "__main__":
    unittest.main()
