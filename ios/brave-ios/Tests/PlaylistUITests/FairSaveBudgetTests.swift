// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Playlist
import XCTest

@testable import PlaylistUI

final class FairSaveBudgetTests: XCTestCase {
  func testOnlyKeptSongsCount() {
    var budget = FairSaveBudget(keptCount: 0)
    XCTAssertTrue(budget.reserve(id: "duplicate", limit: 3, unlocked: false))
    budget.finish(id: "duplicate", keepingItemID: nil)
    XCTAssertEqual(budget.keptCount, 0)
    for id in ["one", "two", "three"] {
      XCTAssertTrue(budget.reserve(id: id, limit: 3, unlocked: false))
      budget.finish(id: id, keepingItemID: id)
    }
    // A failed copy ("needs internet") doesn't count and frees its slot.
    budget.copyEnded(itemID: "three", kept: false)
    budget.copyEnded(itemID: "one", kept: true)
    budget.copyEnded(itemID: "two", kept: true)
    XCTAssertEqual(budget.keptCount, 2)
    XCTAssertTrue(budget.reserve(id: "four", limit: 3, unlocked: false))
  }

  func testSongsBeingKeptHoldTheirSlot() {
    var budget = FairSaveBudget(keptCount: 2)
    XCTAssertTrue(budget.reserve(id: "third", limit: 3, unlocked: false))
    budget.finish(id: "third", keepingItemID: "third")
    XCTAssertFalse(budget.reserve(id: "fourth", limit: 3, unlocked: false))
    budget.copyEnded(itemID: "third", kept: true)
    XCTAssertEqual(budget.keptCount, 3)
    XCTAssertFalse(budget.reserve(id: "fourth", limit: 3, unlocked: false))
  }

  func testInFlightSavesReserveTheLastSlot() {
    var budget = FairSaveBudget(keptCount: 2)
    XCTAssertTrue(budget.reserve(id: "third", limit: 3, unlocked: false))
    XCTAssertFalse(budget.reserve(id: "fourth", limit: 3, unlocked: false))
    budget.finish(id: "third", keepingItemID: nil)
    XCTAssertTrue(budget.reserve(id: "fourth", limit: 3, unlocked: false))
  }

  func testRepeatedCallbacksNeverCountTwice() {
    var budget = FairSaveBudget(keptCount: 0)
    XCTAssertTrue(budget.reserve(id: "same", limit: 3, unlocked: false))
    XCTAssertFalse(budget.reserve(id: "same", limit: 3, unlocked: false))
    budget.finish(id: "same", keepingItemID: "song")
    budget.finish(id: "same", keepingItemID: "song")
    budget.copyEnded(itemID: "song", kept: true)
    budget.copyEnded(itemID: "song", kept: true)
    XCTAssertEqual(budget.keptCount, 1)
  }

  func testUnlockLiftsTheCountLimitNotDeduplication() {
    var budget = FairSaveBudget(keptCount: 1_000)
    XCTAssertFalse(budget.reserve(id: "new", limit: 1_000, unlocked: false))
    XCTAssertTrue(budget.reserve(id: "new", limit: 1_000, unlocked: true))
    XCTAssertFalse(budget.reserve(id: "new", limit: 1_000, unlocked: true))
    budget.finish(id: "new", keepingItemID: "new")
    budget.copyEnded(itemID: "new", kept: true)
    XCTAssertEqual(budget.keptCount, 1_001)
  }

  // Fair Music Browser: over the limit nothing kept is touched; only new saves are refused.
  func testOverTheLimitOnlyNewSavesAreRefused() {
    var budget = FairSaveBudget(keptCount: 1_200)
    XCTAssertEqual(budget.keptCount, 1_200)
    XCTAssertFalse(budget.reserve(id: "new", limit: 1_000, unlocked: false))
    budget.libraryCounted(keptCount: 1_001)
    XCTAssertFalse(budget.reserve(id: "new", limit: 1_000, unlocked: false))
    XCTAssertEqual(budget.keptCount, 1_001)
  }

  // Fair Music Browser: deleting a song gives its free slot back (owner 22 Dec).
  func testDeletingASongGivesItsSlotBack() {
    var budget = FairSaveBudget(keptCount: 3)
    XCTAssertFalse(budget.reserve(id: "four", limit: 3, unlocked: false))
    budget.libraryCounted(keptCount: 2)
    XCTAssertTrue(budget.reserve(id: "four", limit: 3, unlocked: false))
  }

  // Fair Music Browser: a reinstall starts from its (empty) library, not from a stored count.
  func testReinstallStartsFromTheLibrary() {
    var budget = FairSaveBudget(keptCount: 0)
    XCTAssertEqual(budget.keptCount, 0)
    XCTAssertTrue(budget.reserve(id: "first", limit: 1_000, unlocked: false))
  }

  // Fair Music Browser v2: the rating ask happens once, after a kept song (DESIGN 4.8).
  func testRatingAskHappensOnceAfterAKeptSong() {
    var gate = FairReviewGate(didAsk: false, hadKeepProblem: false)
    XCTAssertFalse(gate.shouldAsk(keptSongs: 0, isSheetPresented: false))
    XCTAssertTrue(gate.shouldAsk(keptSongs: 1, isSheetPresented: false))
    XCTAssertTrue(gate.didAsk)
    XCTAssertFalse(gate.shouldAsk(keptSongs: 2, isSheetPresented: false))
  }

  func testRatingAskWaitsWhileASheetIsOpen() {
    var gate = FairReviewGate(didAsk: false, hadKeepProblem: false)
    XCTAssertFalse(gate.shouldAsk(keptSongs: 1, isSheetPresented: true))
    XCTAssertFalse(gate.didAsk)
    XCTAssertTrue(gate.shouldAsk(keptSongs: 1, isSheetPresented: false))
  }

  func testRatingAskSkipsASessionWithAKeepProblem() {
    var gate = FairReviewGate(didAsk: false, hadKeepProblem: true)
    XCTAssertFalse(gate.shouldAsk(keptSongs: 1, isSheetPresented: false))
    XCTAssertFalse(gate.didAsk)
  }

  func testRatingAskNeverRepeatsAcrossLaunches() {
    var gate = FairReviewGate(didAsk: true, hadKeepProblem: false)
    XCTAssertFalse(gate.shouldAsk(keptSongs: 5, isSheetPresented: false))
  }
}
