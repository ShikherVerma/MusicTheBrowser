// Copyright 2026 The Music Browser Authors. MPL-2.0.

import WebKit
import XCTest

@testable import Brave

/// Fair Music Browser: Settings' "Block ads" also governs the ad removal inside `PlaylistScript`.
@MainActor final class PlaylistScriptAdBlockTests: XCTestCase {

  /// What a watch page's own `JSON.parse` returns for its player data with an ad schedule, and what
  /// the page reads back after assigning the same data inline (an empty value first).
  private func parsedKeys(with script: WKUserScript?) async throws -> [[String]] {
    let configuration = WKWebViewConfiguration()
    let base = try XCTUnwrap(PlaylistScriptHandler.loadUserScript(named: "__firefox__"))
    configuration.userContentController.addUserScript(
      WKUserScript(
        source: base,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: false,
        in: .page
      )
    )
    configuration.userContentController.addUserScript(try XCTUnwrap(script))
    configuration.userContentController.addScriptMessageHandler(
      MockMessageHandler(callback: { _ in nil }),
      contentWorld: PlaylistScriptHandler.scriptSandbox,
      name: PlaylistScriptHandler.messageHandlerName
    )
    let webView = WKWebView(frame: .zero, configuration: configuration)
    webView.loadHTMLString(
      "<html><body></body></html>",
      baseURL: URL(string: "https://m.youtube.com/watch?v=hLQl3WQQoQ0")
    )
    for _ in 0..<100 {
      let host = try? await webView.callAsyncJavaScript(
        "return document.readyState === 'complete' ? location.hostname : ''",
        contentWorld: .page
      )
      if host as? String == "m.youtube.com" { break }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    let keys = try await webView.callAsyncJavaScript(
      """
      const data = {
        videoDetails: { videoId: 'hLQl3WQQoQ0' }, playabilityStatus: {},
        adPlacements: [1], playerAds: [1], adSlots: [1],
      };
      window.ytInitialPlayerResponse = undefined;
      window.ytInitialPlayerResponse = data;
      return [JSON.parse(JSON.stringify(data)), window.ytInitialPlayerResponse]
        .map(value => Object.keys(value).sort());
      """,
      contentWorld: .page
    )
    return try XCTUnwrap(keys as? [[String]])
  }

  func testTheAdScheduleIsRemovedWhileAdBlockingIsOn() async throws {
    let keys = try await parsedKeys(with: PlaylistScriptHandler.userScript)
    XCTAssertEqual(keys, Array(repeating: ["playabilityStatus", "videoDetails"], count: 2))
  }

  func testTheAdScheduleStaysWhileAdBlockingIsOff() async throws {
    let keys = try await parsedKeys(with: PlaylistScriptHandler.userScriptKeepingAds)
    let whole = ["adPlacements", "adSlots", "playabilityStatus", "playerAds", "videoDetails"]
    XCTAssertEqual(keys, [whole, whole])
  }
}
