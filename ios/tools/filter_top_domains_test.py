#!/usr/bin/env python3
# Copyright (c) 2026 The Brave Authors. All rights reserved.
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from filter_top_domains import filter_domains


class FilterTopDomainsTest(unittest.TestCase):
    def test_plain_domains(self):
        self.assertEqual(
            filter_domains("youtube.com\nmangalib.me\nnhentai.net\naniwave.to\ngoojara.to\nsoundcloud.com\n"),
            "youtube.com\nsoundcloud.com\n",
        )

    def test_wider_piracy_ecosystem_names(self):
        flagged = ("japscan.lol\nnettruyenup.vn\nasuracomics.gg\nreaperscans.com\ngogoanime3.net\n"
                   "soap2day.rs\n1337x.to\nnyaa.si\nlookmovie2.to\nthepiratebay.org\ntoonily.com\n")
        music = "youtube.com\nmusic.youtube.com\nsoundcloud.com\nbandcamp.com\nmusic.apple.com\n"
        self.assertEqual(filter_domains(flagged + music), music)

    def test_skeletons_use_original_domain_column(self):
        self.assertEqual(
            filter_domains("rnangalib.rne, rnangalibrne, mangalib.me\nhentailib.org, hentailib.org\ngoogle.corn, googlecorn, google.com\n"),
            "google.corn, googlecorn, google.com\n",
        )

    def test_comments_separator_and_order_unchanged(self):
        text = "# manga is excluded\n\nb.com\n###END_TOP_BUCKET###\na.com\n"
        self.assertEqual(filter_domains(text), text)

    def test_case_and_missing_final_newline(self):
        self.assertEqual(filter_domains("MANGABUDDY.COM\nyoutube.com"), "youtube.com")

    def test_cli_creates_output_directory(self):
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / "domains.list"
            output = Path(temp) / "generated" / "domains.list"
            source.write_text("mangalib.me\nyoutube.com\n")
            subprocess.run([sys.executable, str(Path(__file__).with_name("filter_top_domains.py")),
                            str(source), str(output)], check=True)
            self.assertEqual(output.read_text(), "youtube.com\n")


if __name__ == "__main__":
    unittest.main()
