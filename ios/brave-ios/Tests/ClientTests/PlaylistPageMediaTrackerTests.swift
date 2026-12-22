// Copyright (c) 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

@testable import Brave

class PlaylistPageMediaTrackerTests: XCTestCase {
  private let page = "https://www.youtube.com/watch?v=abc"
  private let otherPage = "https://www.youtube.com/watch?v=def"

  // MARK: - PlaylistPageMediaEvent

  func testPlayedMessageParses() {
    let event = PlaylistPageMediaEvent(scriptMessageBody: [
      "securityToken": "token",
      "fairPlayback": "played",
      "isProtected": true,
      "isUserStarted": true,
      "isAudible": true,
      "playedSeconds": 10.25,
    ])
    XCTAssertEqual(
      event,
      PlaylistPageMediaEvent(
        kind: .played,
        isProtected: true,
        isUserStarted: true,
        isAudible: true,
        playedSeconds: 10.25
      )
    )
  }

  // Fair Music Browser: the media that sounds is named, so a silent preview beside it isn't kept.
  func testPlayingMessageNamesItsMedia() {
    let event = PlaylistPageMediaEvent(scriptMessageBody: [
      "fairPlayback": "playing",
      "isAudible": true,
      "mediaSrc": "blob:https://www.youtube.com/0b1c",
    ])
    XCTAssertEqual(event?.mediaSrc, "blob:https://www.youtube.com/0b1c")
    XCTAssertNil(PlaylistPageMediaEvent(scriptMessageBody: ["fairPlayback": "playing"])?.mediaSrc)
  }

  func testPlayingAndEndedMessagesParse() {
    XCTAssertEqual(
      PlaylistPageMediaEvent(scriptMessageBody: ["fairPlayback": "playing"])?.kind,
      .playing
    )
    XCTAssertEqual(
      PlaylistPageMediaEvent(scriptMessageBody: ["fairPlayback": "ended"])?.kind,
      .ended
    )
  }

  func testMissingFlagsReadAsFalse() {
    let event = PlaylistPageMediaEvent(scriptMessageBody: ["fairPlayback": "played"])
    XCTAssertEqual(event?.isProtected, false)
    XCTAssertEqual(event?.isUserStarted, false)
    XCTAssertEqual(event?.isAudible, false)
    XCTAssertEqual(event?.playedSeconds, 0)
  }

  func testDetectedItemAndReadyStateMessagesAreNotPlaybackEvents() {
    XCTAssertNil(
      PlaylistPageMediaEvent(scriptMessageBody: [
        "name": "Song",
        "src": "https://cdn.example/song.mp3",
        "pageSrc": page,
        "detected": true,
      ])
    )
    XCTAssertNil(PlaylistPageMediaEvent(scriptMessageBody: ["state": "complete"]))
    XCTAssertNil(PlaylistPageMediaEvent(scriptMessageBody: ["fairPlayback": "paused"]))
  }

  // MARK: - PlaylistPageMediaTracker

  func testNothingDetectedIsReportedAsNotKept() {
    let tracker = PlaylistPageMediaTracker()
    XCTAssertTrue(tracker.shouldReportNotKept(pageSrc: page, isGatePending: false))
  }

  func testPendingGateDetectionIsNotReported() {
    let tracker = PlaylistPageMediaTracker()
    XCTAssertFalse(tracker.shouldReportNotKept(pageSrc: page, isGatePending: true))
  }

  func testPageWithoutURLIsNotReported() {
    let tracker = PlaylistPageMediaTracker()
    XCTAssertFalse(tracker.shouldReportNotKept(pageSrc: nil, isGatePending: false))
  }

  func testAddedOrExistingAtDeadlineCountsAsKept() {
    for action in [PlaylistAutoAddGate.DeadlineAction.add, .markExisting] {
      var tracker = PlaylistPageMediaTracker()
      tracker.gateResolved(action, pageSrc: page)
      XCTAssertEqual(tracker.keptPageSrc, page)
      XCTAssertFalse(tracker.shouldReportNotKept(pageSrc: page, isGatePending: false))
    }
  }

  func testDropOrRescheduleKeepsNothing() {
    for action in [PlaylistAutoAddGate.DeadlineAction.drop, .reschedule] {
      var tracker = PlaylistPageMediaTracker()
      tracker.gateResolved(action, pageSrc: page)
      XCTAssertNil(tracker.keptPageSrc)
      XCTAssertTrue(tracker.shouldReportNotKept(pageSrc: page, isGatePending: false))
    }
  }

  func testKeptPageDoesNotCoverAnotherPage() {
    var tracker = PlaylistPageMediaTracker()
    tracker.gateResolved(.add, pageSrc: page)
    XCTAssertTrue(tracker.shouldReportNotKept(pageSrc: otherPage, isGatePending: false))
  }

  func testLeavingThePageForgetsTheKeep() {
    var tracker = PlaylistPageMediaTracker()
    tracker.gateResolved(.add, pageSrc: page)
    tracker.pageDidChange(to: page)
    XCTAssertEqual(tracker.keptPageSrc, page)
    tracker.pageDidChange(to: otherPage)
    XCTAssertNil(tracker.keptPageSrc)
  }

  func testSongEndIsKeptOnlyForAKeptPage() {
    var tracker = PlaylistPageMediaTracker()
    XCTAssertFalse(tracker.isKeptSongEnd(pageSrc: page, itemState: .none))
    XCTAssertFalse(tracker.isKeptSongEnd(pageSrc: page, itemState: .newItem))
    XCTAssertTrue(tracker.isKeptSongEnd(pageSrc: page, itemState: .existingItem))
    XCTAssertFalse(tracker.isKeptSongEnd(pageSrc: nil, itemState: .existingItem))
    tracker.gateResolved(.add, pageSrc: page)
    XCTAssertTrue(tracker.isKeptSongEnd(pageSrc: page, itemState: .none))
  }
}
