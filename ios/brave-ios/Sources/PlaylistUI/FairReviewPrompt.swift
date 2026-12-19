// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import Preferences
import StoreKit
import UIKit

/// Fair Music Browser v2: the rules for the one rating ask (DESIGN 4.8, kit rule 2): once, after
/// a song is kept, never over a sheet, never in a session with a failed or refused keep.
struct FairReviewGate {
  var didAsk: Bool
  var hadKeepProblem: Bool

  /// Whether to ask now. Returns `true` at most once; the caller then records `didAsk`.
  mutating func shouldAsk(keptSongs: Int, isSheetPresented: Bool) -> Bool {
    guard !didAsk, !hadKeepProblem, !isSheetPresented, keptSongs > 0 else { return false }
    didAsk = true
    return true
  }
}

/// Fair Music Browser v2: our own rating flag, not Brave's `AppReviewManager` (its criteria are
/// launches, bookmarks and VPN).
@MainActor public enum FairReviewPrompt {
  private static var hadKeepProblemThisSession = false

  /// Call when a keep fails or a protected stream isn't kept; no ask for the rest of the session.
  public static func noteKeepProblem() {
    hadKeepProblemThisSession = true
  }

  /// Asks once if the rules allow it. Music calls this after the first-song notification;
  /// Browse calls it when the third kept song ends if Music hasn't been opened yet.
  @discardableResult
  public static func askIfDue(
    keptSongs: Int,
    isSheetPresented: Bool,
    in windowScene: UIWindowScene? = nil
  ) -> Bool {
    guard let scene = windowScene ?? activeWindowScene else { return false }
    var gate = FairReviewGate(
      didAsk: Preferences.FairMusicUI.didRequestReview.value,
      hadKeepProblem: hadKeepProblemThisSession
    )
    guard gate.shouldAsk(keptSongs: keptSongs, isSheetPresented: isSheetPresented) else {
      return false
    }
    Preferences.FairMusicUI.didRequestReview.value = true
    AppStore.requestReview(in: scene)
    return true
  }

  /// Browse's fallback (DESIGN 4.8): Music wasn't opened before the third song was kept, so ask
  /// when that song ends on the page.
  @discardableResult
  public static func askAfterPageSongEnded(keptSongs: Int, isSheetPresented: Bool) -> Bool {
    guard keptSongs >= 3 else { return false }
    return askIfDue(keptSongs: keptSongs, isSheetPresented: isSheetPresented)
  }

  private static var activeWindowScene: UIWindowScene? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
  }
}
