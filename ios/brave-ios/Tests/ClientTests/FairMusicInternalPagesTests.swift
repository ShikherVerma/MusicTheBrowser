// Copyright 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

@testable import Brave

// Fair Music Browser: 2.5.19. Only the licences page is reachable; flags, wallet and Leo pages
// are not.
@MainActor
final class FairMusicInternalPagesTests: XCTestCase {
  func testLicencesPageIsAllowed() {
    for page in ["brave://credits", "chrome://credits/"] {
      XCTAssertTrue(
        BrowserViewController.isFairMusicAllowedInternalPage(URL(string: page)!),
        page
      )
    }
  }

  func testHiddenFeatureAndDebugPagesAreBlocked() {
    for page in [
      "brave://flags", "chrome://flags/#brave-ai-chat", "brave://version", "brave://wallet",
      "brave://wallet/crypto/portfolio/assets", "brave://leo-ai", "chrome://leo-ai",
      "chrome-untrusted://chat", "brave://skus-internals", "brave://ads-internals",
      "brave://sync-internals", "brave://account",
    ] {
      XCTAssertFalse(
        BrowserViewController.isFairMusicAllowedInternalPage(URL(string: page)!),
        page
      )
    }
  }
}
