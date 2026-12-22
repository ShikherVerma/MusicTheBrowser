// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Shared
import UIKit
import UIKit.UIGestureRecognizerSubclass
import Web

extension TabDataValues {
  private struct FairRestoredMediaHoldKey: TabDataKey {
    static var defaultValue: FairRestoredMediaHold?
  }
  /// Fair Music Browser: set while a page brought back from the last session waits for the user.
  var fairRestoredMediaHold: FairRestoredMediaHold? {
    get { self[FairRestoredMediaHoldKey.self] }
    set { self[FairRestoredMediaHoldKey.self] = newValue }
  }
}

/// Fair Music Browser: a page brought back from the last session doesn't start sound by itself;
/// like a music app, the app reopens paused. The page's media is suspended until the user
/// touches the page or the tab shows another page. Then whatever the page started on its own is
/// paused, and the user's own play works as usual.
final class FairRestoredMediaHold: NSObject, TabObserver {
  private weak var tab: (any TabState)?
  /// The restored page; another page ends the hold.
  private var heldPage: URL?
  private let firstTouch = FirstTouchRecognizer(target: nil, action: nil)

  /// Holds the media of `tab`, which is being restored.
  static func hold(_ tab: some TabState) {
    guard tab.fairRestoredMediaHold == nil else { return }
    tab.fairRestoredMediaHold = FairRestoredMediaHold(tab: tab)
  }

  private init(tab: some TabState) {
    self.tab = tab
    heldPage = tab.visibleURL?.withoutFragment
    super.init()
    tab.setAllMediaPlaybackSuspended(true)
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
    tab.setAllMediaPlaybackSuspended(true)
  }

  private func release() {
    guard let tab else { return }
    tab.pauseAllMediaPlayback()
    tab.setAllMediaPlaybackSuspended(false)
    firstTouch.view?.removeGestureRecognizer(firstTouch)
    tab.removeObserver(self)
    tab.fairRestoredMediaHold = nil
  }

  // MARK: - TabObserver

  func tabDidCommitNavigation(_ tab: some TabState) {
    // A new web content process starts unsuspended.
    if heldPage == nil || tab.visibleURL?.withoutFragment == heldPage {
      tab.setAllMediaPlaybackSuspended(true)
    }
  }

  func tabDidUpdateURL(_ tab: some TabState) {
    let page = tab.visibleURL?.withoutFragment
    if heldPage == nil {
      heldPage = page
    } else if page != heldPage {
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
