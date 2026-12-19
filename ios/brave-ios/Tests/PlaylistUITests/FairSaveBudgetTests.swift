// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Playlist
import XCTest

@testable import PlaylistUI

final class FairSaveBudgetTests: XCTestCase {
  func testOnlyCreatedSongsConsumeCapacity() {
    var budget = FairSaveBudget(count: 0)
    XCTAssertTrue(budget.reserve(id: "failed", limit: 3, unlocked: false))
    budget.finish(id: "failed", created: false)
    XCTAssertEqual(budget.count, 0)
    for id in ["one", "two", "three"] {
      XCTAssertTrue(budget.reserve(id: id, limit: 3, unlocked: false))
      budget.finish(id: id, created: true)
    }
    XCTAssertEqual(budget.count, 3)
    XCTAssertFalse(budget.reserve(id: "four", limit: 3, unlocked: false))
  }

  func testInFlightSavesReserveTheLastSlot() {
    var budget = FairSaveBudget(count: 2)
    XCTAssertTrue(budget.reserve(id: "third", limit: 3, unlocked: false))
    XCTAssertFalse(budget.reserve(id: "fourth", limit: 3, unlocked: false))
    budget.finish(id: "third", created: false)
    XCTAssertTrue(budget.reserve(id: "fourth", limit: 3, unlocked: false))
  }

  func testRepeatedCallbacksNeverCountTwice() {
    var budget = FairSaveBudget(count: 0)
    XCTAssertTrue(budget.reserve(id: "same", limit: 3, unlocked: false))
    XCTAssertFalse(budget.reserve(id: "same", limit: 3, unlocked: false))
    budget.finish(id: "same", created: true)
    budget.finish(id: "same", created: true)
    XCTAssertEqual(budget.count, 1)
  }

  func testUnlockLiftsTheCountLimitNotDeduplication() {
    var budget = FairSaveBudget(count: 1_000)
    XCTAssertFalse(budget.reserve(id: "new", limit: 1_000, unlocked: false))
    XCTAssertTrue(budget.reserve(id: "new", limit: 1_000, unlocked: true))
    XCTAssertFalse(budget.reserve(id: "new", limit: 1_000, unlocked: true))
    budget.finish(id: "new", created: true)
    XCTAssertEqual(budget.count, 1_001)
  }

  func testLibraryFloorDoesNotReturnCapacity() {
    var budget = FairSaveBudget(count: 1_200)
    XCTAssertEqual(budget.count, 1_200)
    XCTAssertFalse(budget.reserve(id: "after-deletion", limit: 1_000, unlocked: false))
    budget.finish(id: "not-reserved", created: true)
    XCTAssertEqual(budget.count, 1_200)
  }

  // Fair Music Browser v2: deleting songs never gives free songs back (DESIGN 4.3).
  func testDeletingSongsDoesNotRefundFreeSongs() {
    var budget = FairSaveBudget(count: 0)
    for id in ["one", "two", "three"] {
      XCTAssertTrue(budget.reserve(id: id, limit: 3, unlocked: false))
      budget.finish(id: id, created: true)
    }
    // The library now holds one song after two deletions; the lifetime count is what's restored.
    let restored = FairSaveBudget(count: max(budget.count, 1))
    XCTAssertEqual(restored.count, 3)
    var afterDeletion = restored
    XCTAssertFalse(afterDeletion.reserve(id: "four", limit: 3, unlocked: false))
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
