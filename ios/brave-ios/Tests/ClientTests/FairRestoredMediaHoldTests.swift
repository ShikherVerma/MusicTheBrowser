// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Web
import XCTest

@testable import Brave

/// Fair Music Browser: a restored page waits for the user, and leaves nothing suspended behind
/// (fair-qa round 2, F9: WebKit counts suspensions, and a page left suspended reports
/// `.suspended` even while it plays, so Music didn't show its song).
@MainActor
final class FairRestoredMediaHoldTests: XCTestCase {
  func testReleaseResumesEverySuspension() throws {
    let tab = FakeTabState()
    let page = try XCTUnwrap(URL(string: "https://m.youtube.com/watch?v=dQw4w9WgXcQ"))
    tab.visibleURL = page
    FairRestoredMediaHold.hold(tab, page: page)
    let hold = try XCTUnwrap(tab.fairRestoredMediaHold)
    hold.tabDidCommitNavigation(tab)
    hold.pageStartedPlaying()
    hold.pageStartedPlaying()
    XCTAssertGreaterThan(tab.mediaPlaybackSuspensions, 0)

    // Another site ends the hold.
    tab.visibleURL = URL(string: "https://www.google.com/search?q=song")
    hold.tabDidUpdateURL(tab)
    XCTAssertNil(tab.fairRestoredMediaHold)
    XCTAssertEqual(tab.mediaPlaybackSuspensions, 0)
  }

  func testHomeIsNotHeld() throws {
    let tab = FakeTabState()
    FairRestoredMediaHold.hold(tab, page: try XCTUnwrap(URL(string: "internal://local/about/home")))
    XCTAssertNil(tab.fairRestoredMediaHold)
    XCTAssertEqual(tab.mediaPlaybackSuspensions, 0)
  }
}
