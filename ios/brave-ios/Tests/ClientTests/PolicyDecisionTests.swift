// Copyright 2026 The Music Browser Authors. MPL-2.0.

import XCTest

@testable import Web

/// Fair Music Browser: a load that replaces a cancelled navigation starts after the web view has
/// the cancel (fair-qa round 6, B11: an http address upgraded to https left the tab at that first
/// address, so the songs played after it weren't kept).
@MainActor
final class PolicyDecisionTests: XCTestCase {
  private let tabID = UUID()
  private let request = URLRequest(url: URL(string: "https://music.youtube.com/watch?v=abc")!)

  /// What `ChromiumTabState.loadRequest` does.
  private func load(_ request: URLRequest, in tabID: UUID, log: inout [String]) {
    if !PolicyDecision.hold(request, for: tabID) { log.append("load") }
  }

  func testTheReplacementLoadsAfterTheCancel() async {
    var log: [String] = []
    await PolicyDecision.make(for: tabID) {
      load(request, in: tabID, log: &log)
      await Task.yield()
      return .cancel
    } answer: { policy in
      XCTAssertEqual(policy, .cancel)
      log.append("cancel")
    } load: { replacement in
      XCTAssertEqual(replacement, request)
      load(replacement, in: tabID, log: &log)
    }
    XCTAssertEqual(log, ["cancel", "load"])
  }

  func testOtherLoadsAreNotHeld() async {
    var log: [String] = []
    load(request, in: tabID, log: &log)
    XCTAssertEqual(log, ["load"])
    await PolicyDecision.make(for: tabID) {
      load(request, in: UUID(), log: &log)
      return .allow
    } answer: { _ in
      log.append("allow")
    } load: { _ in
      XCTFail("Nothing was held")
    }
    XCTAssertEqual(log, ["load", "load", "allow"])
  }

  /// A task that a decider started and that outlives the decision loads at once.
  func testALoadAfterTheDecisionIsNotHeld() async {
    var late: Task<Bool, Never>?
    let decided = expectation(description: "decided")
    await PolicyDecision.make(for: tabID) {
      late = Task { @MainActor in
        await self.fulfillment(of: [decided])
        return PolicyDecision.hold(self.request, for: self.tabID)
      }
      return .allow
    } answer: { _ in
      decided.fulfill()
    } load: { _ in
      XCTFail("Nothing was held")
    }
    let held = await late?.value
    XCTAssertEqual(held, false)
  }
}
