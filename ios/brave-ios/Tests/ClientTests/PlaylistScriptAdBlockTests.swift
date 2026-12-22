// Copyright 2026 The Music Browser Authors. MPL-2.0.

import WebKit
import XCTest

@testable import Brave

/// Fair Music Browser: Settings' "Block ads" also governs the ad removal inside `PlaylistScript`.
@MainActor final class PlaylistScriptAdBlockTests: XCTestCase {

  /// What a watch page's own `JSON.parse` returns for its player data with an ad schedule.
  private func parsedKeys(with script: WKUserScript?) async throws -> [String] {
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
      return Object.keys(JSON.parse(JSON.stringify({
        videoDetails: { videoId: 'hLQl3WQQoQ0' }, playabilityStatus: {},
        adPlacements: [1], playerAds: [1], adSlots: [1],
      }))).sort()
      """,
      contentWorld: .page
    )
    return try XCTUnwrap(keys as? [String])
  }

  func testTheAdScheduleIsRemovedWhileAdBlockingIsOn() async throws {
    let keys = try await parsedKeys(with: PlaylistScriptHandler.userScript)
    XCTAssertEqual(keys, ["playabilityStatus", "videoDetails"])
  }

  func testTheAdScheduleStaysWhileAdBlockingIsOff() async throws {
    let keys = try await parsedKeys(with: PlaylistScriptHandler.userScriptKeepingAds)
    XCTAssertEqual(keys, ["adPlacements", "adSlots", "playabilityStatus", "playerAds", "videoDetails"])
  }
}
