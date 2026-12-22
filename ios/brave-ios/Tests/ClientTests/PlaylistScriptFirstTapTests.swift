// Copyright 2026 The Music Browser Authors. MPL-2.0.

import WebKit
import XCTest

@testable import Brave

/// Fair Music Browser: a restored page's own start is refused, some sites answer with a hint over the page, and the
/// tap that closes the hint often gets no click. What that tap uncovered gets the click, once.
@MainActor final class PlaylistScriptFirstTapTests: XCTestCase {

  /// The clicks a page's Play button gets from one tap on it, 0.8 s after the finger lifts.
  private func clicks(
    isRefused: Bool = true,
    isCovered: Bool = true,
    fingerMoves: Int = 0,
    systemSendsClick: Bool = false
  ) async throws -> Int {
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
    configuration.userContentController.addUserScript(
      try XCTUnwrap(PlaylistScriptHandler.userScript)
    )
    configuration.userContentController.addScriptMessageHandler(
      MockMessageHandler(callback: { _ in nil }),
      contentWorld: PlaylistScriptHandler.scriptSandbox,
      name: PlaylistScriptHandler.messageHandlerName
    )
    let webView = WKWebView(
      frame: CGRect(x: 0, y: 0, width: 320, height: 480),
      configuration: configuration
    )
    webView.loadHTMLString(
      """
      <html><body style="margin:0"><audio id="song"></audio>
      <button id="play" style="position:fixed;left:0;top:0;width:200px;height:100px">Play</button>
      <div id="hint" style="position:fixed;left:0;top:0;width:300px;height:300px"></div>
      </body></html>
      """,
      baseURL: URL(string: "https://music.example.com/")
    )
    for _ in 0..<100 {
      let host = try? await webView.callAsyncJavaScript(
        "return document.readyState === 'complete' ? location.hostname : ''",
        contentWorld: .page
      )
      if host as? String == "music.example.com" { break }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    // As the app holds a restored page.
    await webView.setAllMediaPlaybackSuspended(isRefused)
    let count = try await webView.callAsyncJavaScript(
      """
      const button = document.getElementById('play'), hint = document.getElementById('hint');
      let clicks = 0;
      button.addEventListener('click', () => { clicks++; });
      if (isRefused) {
        const refusal = await document.getElementById('song').play().catch(error => error.name);
        if (refusal !== 'NotAllowedError') return -1;
      }
      if (!isCovered) hint.remove();
      const touched = document.elementFromPoint(50, 50);
      const send = (type, y) => {
        const touch = { clientX: 50, clientY: y };
        const event = new Event(type, { bubbles: true, cancelable: true, composed: true });
        Object.defineProperty(event, 'touches', { value: type === 'touchstart' ? [touch] : [] });
        Object.defineProperty(event, 'changedTouches', { value: [touch] });
        touched.dispatchEvent(event);
      };
      send('touchstart', 50);
      send('touchend', 50 + fingerMoves);
      hint.remove();
      if (systemSendsClick) button.click();
      await new Promise(resolve => setTimeout(resolve, 800));
      return clicks;
      """,
      arguments: [
        "isRefused": isRefused, "isCovered": isCovered, "fingerMoves": fingerMoves,
        "systemSendsClick": systemSendsClick,
      ],
      contentWorld: .page
    )
    return try XCTUnwrap(count as? Int)
  }

  func testTheButtonUnderAClosedHintGetsTheClick() async throws {
    let count = try await clicks()
    XCTAssertEqual(count, 1)
  }

  func testAClickFromTheSystemIsNotRepeated() async throws {
    let count = try await clicks(systemSendsClick: true)
    XCTAssertEqual(count, 1)
  }

  func testATapThatUncoversNothingIsLeftAlone() async throws {
    let count = try await clicks(isCovered: false)
    XCTAssertEqual(count, 0)
  }

  func testAScrollIsNotATap() async throws {
    let count = try await clicks(fingerMoves: 40)
    XCTAssertEqual(count, 0)
  }

  func testAPageThatWasNotRefusedIsLeftAlone() async throws {
    let count = try await clicks(isRefused: false)
    XCTAssertEqual(count, 0)
  }
}
