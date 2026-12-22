// Copyright 2026 The Music Browser Authors. MPL-2.0.

import UIKit
import UIKit.UIGestureRecognizerSubclass
import Web

extension TabDataValues {
  private struct FairRestoredMediaHoldKey: TabDataKey {
    static var defaultValue: FairRestoredMediaHold?
  }
  /// Fair Music Browser: set while a page brought back from the last session, or by Back or
  /// Forward, waits for the user.
  var fairRestoredMediaHold: FairRestoredMediaHold? {
    get { self[FairRestoredMediaHoldKey.self] }
    set { self[FairRestoredMediaHoldKey.self] = newValue }
  }

  private struct FairBackForwardPageKey: TabDataKey {
    static var defaultValue: URL?
  }
  /// Fair Music Browser: the page a Back or Forward goes to, until its navigation starts.
  fileprivate var fairBackForwardPage: URL? {
    get { self[FairBackForwardPageKey.self] }
    set { self[FairBackForwardPageKey.self] = newValue }
  }
}

/// Fair Music Browser: a page brought back from the last session, or by Back or Forward, doesn't
/// start sound by itself; like a music app, the app reopens paused, and going back never takes
/// over from Music. The page's media is suspended until the user touches the page or the tab
/// loads another page. Then whatever the page started on its own is paused, and the user's own
/// play works as usual.
final class FairRestoredMediaHold: NSObject, TabObserver {
  private weak var tab: (any TabState)?
  /// The restored page. Another site ends the hold; the restored site may still rewrite its own
  /// address (a player's queue parameters) without the user.
  private let heldPage: URL
  /// The restore itself has committed; a later page load (typed, a link) ends the hold.
  private var didCommitRestore = false
  /// WebKit counts suspensions: playback stays suspended (and the page reports `.suspended`, even
  /// for media it plays later) until each one is resumed. The hold resumes as often as it suspended.
  private var suspensions = 0
  private let firstTouch = FirstTouchRecognizer(target: nil, action: nil)
  private var isReleased = false

  /// Holds the media of `tab`, which is restoring the web page `page` (Home and other internal
  /// pages play nothing, so they aren't held). A hold still waiting ends first.
  static func hold(_ tab: some TabState, page: URL) {
    guard ["http", "https"].contains(page.scheme ?? "") else { return }
    tab.fairRestoredMediaHold?.release()
    tab.fairRestoredMediaHold = FairRestoredMediaHold(tab: tab, page: page)
  }

  /// A main-frame navigation is asked for. Back and Forward are held once they start loading
  /// a page (`navigationDidStart`); a step within the same page never starts loading, so the
  /// page's song carries on.
  static func navigationRequested(_ tab: some TabState, to page: URL, info: WebRequestInfo) {
    guard info.isMainFrame else { return }
    tab.fairBackForwardPage = info.navigationType == .backForward ? page : nil
  }

  static func navigationDidStart(_ tab: some TabState) {
    guard let page = tab.fairBackForwardPage else { return }
    tab.fairBackForwardPage = nil
    hold(tab, page: page)
  }

  private init(tab: some TabState, page: URL) {
    self.tab = tab
    heldPage = page
    super.init()
    suspend(tab)
    tab.addObserver(self)
    firstTouch.onTouch = { [weak self] in
      // After the recognizer's touch handling; the page's own click comes later still.
      DispatchQueue.main.async { self?.release() }
    }
    tab.view.addGestureRecognizer(firstTouch)
  }

  /// The page started sound before its suspension reached it: pause it again.
  func pageStartedPlaying() {
    guard let tab else { return }
    tab.pauseAllMediaPlayback()
    suspend(tab)
  }

  private func suspend(_ tab: some TabState) {
    suspensions += 1
    tab.setAllMediaPlaybackSuspended(true)
  }

  private func release() {
    guard !isReleased, let tab else { return }
    isReleased = true
    tab.pauseAllMediaPlayback()
    for _ in 0..<suspensions {
      tab.setAllMediaPlaybackSuspended(false)
    }
    suspensions = 0
    firstTouch.view?.removeGestureRecognizer(firstTouch)
    tab.removeObserver(self)
    if tab.fairRestoredMediaHold === self {
      tab.fairRestoredMediaHold = nil
    }
  }

  // MARK: - TabObserver

  func tabDidStartNavigation(_ tab: some TabState) {
    if didCommitRestore {
      release()
    }
  }

  func tabDidCommitNavigation(_ tab: some TabState) {
    // A new web content process starts unsuspended.
    if !didCommitRestore {
      didCommitRestore = true
      suspend(tab)
    }
  }

  func tabDidUpdateURL(_ tab: some TabState) {
    // The restore itself may pass through no address first.
    if let host = tab.visibleURL?.host(), host != heldPage.host() {
      release()
    }
  }

  func tabWillBeDestroyed(_ tab: some TabState) {
    tab.removeObserver(self)
  }
}

/// Reports the first touch on the page without taking it: it never recognizes, so the page gets
/// every touch as usual.
private final class FirstTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
  var onTouch: (() -> Void)?

  override init(target: Any?, action: Selector?) {
    super.init(target: target, action: action)
    cancelsTouchesInView = false
    delaysTouchesBegan = false
    delaysTouchesEnded = false
    delegate = self
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    onTouch?()
    state = .failed
  }

  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    true
  }
}
