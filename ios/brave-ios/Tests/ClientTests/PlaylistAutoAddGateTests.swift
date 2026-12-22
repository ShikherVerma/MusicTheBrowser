// Copyright (c) 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import Data
import XCTest

@testable import Brave

class PlaylistAutoAddGateTests: XCTestCase {
  private let page = "https://www.youtube.com/watch?v=abc"
  private let ad = PlaylistAutoAddGate.Candidate(
    src: "https://cdn.example/ad.mp4",
    pageSrc: "https://www.youtube.com/watch?v=abc"
  )
  private let content = PlaylistAutoAddGate.Candidate(
    src: "https://cdn.example/content.mp4",
    pageSrc: "https://www.youtube.com/watch?v=abc"
  )

  func testWatchIdentityIgnoresMixAndHostButNotVideo() {
    let watch = "https://m.youtube.com/watch?v=dQw4w9WgXcQ"
    for host in ["www.youtube.com", "music.youtube.com", "m.youtube.com"] {
      let url = URL(string: "https://\(host)/watch?list=RDabc&v=dQw4w9WgXcQ&t=7#index")
      XCTAssertEqual(PlaylistInfo.watchPage(url), watch)
    }
    XCTAssertNotEqual(PlaylistInfo.watchPage(URL(string: watch + "x")), watch)
    XCTAssertNil(PlaylistInfo.watchPage(URL(string: "https://notyoutube.com/watch?v=dQw4w9WgXcQ")))
    XCTAssertNil(PlaylistInfo.watchPage(URL(string: "https://m.youtube.com/results?v=dQw4w9WgXcQ")))
  }

  // Fair Music Browser: a YouTube player embedded in another page (search results) reports its
  // video's watch page, whatever its own address says.
  func testEmbeddedPlayerIsRecognizedByItsAddress() {
    for url in [
      "https://www.youtube.com/embed/dQw4w9WgXcQ?autoplay=1&enablejsapi=1",
      "https://www.youtube.com/embed?enablejsapi=1&rel=0&autoplay=0&playsinline=1&hl=en-IN",
      "https://www.youtube.com/embed/?enablejsapi=1&origin=https%3A%2F%2Fwww.google.com",
      "https://www.youtube-nocookie.com/embed/videoseries?list=PL123",
    ] {
      XCTAssertTrue(PlaylistInfo.isEmbeddedPlayer(URL(string: url)), url)
    }
    for url in [
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
      "https://example.com/embed/dQw4w9WgXcQ",
      "http://www.youtube.com/embed/dQw4w9WgXcQ",
      "https://music.youtube.com/embed/dQw4w9WgXcQ",
      "https://www.youtube.com/embedded",
    ] {
      XCTAssertFalse(PlaylistInfo.isEmbeddedPlayer(URL(string: url)), url)
    }
  }

  func testConfirmDelayIsTenSeconds() {
    XCTAssertEqual(PlaylistAutoAddGate.autoAddConfirmDelay, 10)
  }

  func testAdStateQueryMatchesYouTubeAdClasses() {
    XCTAssertEqual(
      PlaylistAutoAddGate.adStateQuery,
      "!!document.querySelector('.ad-showing, .ad-interrupting')"
    )
  }

  func testFirstDetectionStartsPending() {
    var gate = PlaylistAutoAddGate()
    XCTAssertEqual(gate.receive(content), .replacePending)
    XCTAssertEqual(gate.pending, content)
  }

  func testSameSourceTwiceKeepsOnePending() {
    var gate = PlaylistAutoAddGate()
    XCTAssertEqual(gate.receive(content), .replacePending)
    XCTAssertEqual(gate.receive(content), .ignore)
    XCTAssertEqual(gate.pending, content)
  }

  func testNewSourceReplacesPending() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(ad)
    XCTAssertEqual(gate.receive(content), .replacePending)
    XCTAssertEqual(gate.pending, content)
  }

  func testAdShowingAtDeadlineReschedulesAndDoesNotAdd() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(ad)
    let action = gate.resolveDeadline(
      currentPageSrc: page,
      isAdShowing: true,
      existsByMediaSrc: false,
      existsByPageSrc: false
    )
    XCTAssertEqual(action, .reschedule)
    XCTAssertEqual(gate.pending, ad)
  }

  func testPreRollThenContentAddsOnlyContent() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(ad)
    XCTAssertEqual(
      gate.resolveDeadline(
        currentPageSrc: page,
        isAdShowing: true,
        existsByMediaSrc: false,
        existsByPageSrc: false
      ),
      .reschedule
    )
    XCTAssertEqual(gate.receive(content), .replacePending)
    XCTAssertEqual(
      gate.resolveDeadline(
        currentPageSrc: page,
        isAdShowing: false,
        existsByMediaSrc: false,
        existsByPageSrc: false
      ),
      .add
    )
    XCTAssertNil(gate.pending)
  }

  func testPageChangedAtDeadlineDrops() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(content)
    let action = gate.resolveDeadline(
      currentPageSrc: "https://www.youtube.com/watch?v=other",
      isAdShowing: false,
      existsByMediaSrc: false,
      existsByPageSrc: false
    )
    XCTAssertEqual(action, .drop)
    XCTAssertNil(gate.pending)
  }

  func testExistingItemAtDeadlineIsNotAdded() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(content)
    XCTAssertEqual(
      gate.resolveDeadline(
        currentPageSrc: page,
        isAdShowing: false,
        existsByMediaSrc: true,
        existsByPageSrc: false
      ),
      .markExisting
    )

    _ = gate.receive(content)
    XCTAssertEqual(
      gate.resolveDeadline(
        currentPageSrc: page,
        isAdShowing: false,
        existsByMediaSrc: false,
        existsByPageSrc: true
      ),
      .markExisting
    )
    XCTAssertNil(gate.pending)
  }

  func testDeadlineWithoutPendingDrops() {
    var gate = PlaylistAutoAddGate()
    XCTAssertEqual(
      gate.resolveDeadline(
        currentPageSrc: page,
        isAdShowing: false,
        existsByMediaSrc: false,
        existsByPageSrc: false
      ),
      .drop
    )
  }

  func testNavigationAwayForgetsPending() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(content)
    XCTAssertFalse(gate.pageDidChange(to: page))
    XCTAssertEqual(gate.pending, content)
    XCTAssertTrue(gate.pageDidChange(to: "https://www.youtube.com/watch?v=other"))
    XCTAssertNil(gate.pending)
  }

  func testCancelForgetsPending() {
    var gate = PlaylistAutoAddGate()
    _ = gate.receive(content)
    gate.cancel()
    XCTAssertNil(gate.pending)
    XCTAssertEqual(gate.receive(content), .replacePending)
  }
}
