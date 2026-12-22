// Copyright 2026 The Music Browser Authors. MPL-2.0.

import XCTest

@testable import Brave
@testable import Web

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

  // MARK: - Back and Forward (fair-qa round 3: Back to a YouTube Music page started its song
  // with sound and stopped Music's)

  private func request(_ type: WebNavigationType, isMainFrame: Bool = true) -> WebRequestInfo {
    WebRequestInfo(
      navigationType: type,
      isMainFrame: isMainFrame,
      isNewWindow: false,
      isUserInitiated: true,
      isCrossOriginFrame: false,
      isCrossOriginWindow: false,
      hasUserTappedRecently: true
    )
  }

  func testBackIsHeldOnceItStartsLoading() throws {
    let tab = FakeTabState()
    let page = try XCTUnwrap(URL(string: "https://music.youtube.com/watch?v=dQw4w9WgXcQ"))
    FairRestoredMediaHold.navigationRequested(tab, to: page, info: request(.backForward))
    XCTAssertNil(tab.fairRestoredMediaHold)
    FairRestoredMediaHold.navigationDidStart(tab)
    XCTAssertNotNil(tab.fairRestoredMediaHold)
    XCTAssertGreaterThan(tab.mediaPlaybackSuspensions, 0)
  }

  func testOtherNavigationsAreNotHeld() throws {
    let tab = FakeTabState()
    let page = try XCTUnwrap(URL(string: "https://music.youtube.com/watch?v=dQw4w9WgXcQ"))
    FairRestoredMediaHold.navigationRequested(tab, to: page, info: request(.linkActivated))
    FairRestoredMediaHold.navigationDidStart(tab)
    XCTAssertNil(tab.fairRestoredMediaHold)
    // A Back that stays within the page starts no load; the next navigation isn't held.
    FairRestoredMediaHold.navigationRequested(tab, to: page, info: request(.backForward))
    FairRestoredMediaHold.navigationRequested(tab, to: page, info: request(.other))
    FairRestoredMediaHold.navigationDidStart(tab)
    XCTAssertNil(tab.fairRestoredMediaHold)
    // A frame's Back isn't the page's.
    FairRestoredMediaHold.navigationRequested(
      tab, to: page, info: request(.backForward, isMainFrame: false)
    )
    FairRestoredMediaHold.navigationDidStart(tab)
    XCTAssertNil(tab.fairRestoredMediaHold)
    XCTAssertEqual(tab.mediaPlaybackSuspensions, 0)
  }

  func testANewHoldEndsTheWaitingOne() throws {
    let tab = FakeTabState()
    let restored = try XCTUnwrap(URL(string: "https://m.youtube.com/watch?v=dQw4w9WgXcQ"))
    let back = try XCTUnwrap(URL(string: "https://music.youtube.com/"))
    FairRestoredMediaHold.hold(tab, page: restored)
    let first = try XCTUnwrap(tab.fairRestoredMediaHold)
    first.tabDidCommitNavigation(tab)
    FairRestoredMediaHold.navigationRequested(tab, to: back, info: request(.backForward))
    FairRestoredMediaHold.navigationDidStart(tab)
    let second = try XCTUnwrap(tab.fairRestoredMediaHold)
    XCTAssertFalse(first === second)
    // The first hold's own end (it saw the navigation start) leaves the new one in place.
    first.tabDidStartNavigation(tab)
    XCTAssertTrue(tab.fairRestoredMediaHold === second)
    XCTAssertEqual(tab.mediaPlaybackSuspensions, 1)

    tab.visibleURL = URL(string: "https://www.google.com/search?q=song")
    second.tabDidUpdateURL(tab)
    XCTAssertNil(tab.fairRestoredMediaHold)
    XCTAssertEqual(tab.mediaPlaybackSuspensions, 0)
  }
}
