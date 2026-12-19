// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import Preferences

// Fair Music Browser v2: one-time moments in Music. Named apart from any Browse-side
// `FairMusic` namespace so the two lanes can't collide.
extension Preferences {
  final class FairMusicUI {
    /// The one rating ask has been made (DESIGN 4.8); the OS caps repeats beyond that.
    static let didRequestReview = Option<Bool>(key: "fair.music.didRequestReview", default: false)
    /// "Your first song is kept" has been shown (or skipped for a library that predates it).
    static let didShowFirstSongNotice = Option<Bool>(
      key: "fair.music.didShowFirstSongNotice",
      default: false
    )
    /// Lifetime kept count the last time Music was opened, for "All kept on this iPhone".
    static let keptCountAtLastOpen = Option<Int>(key: "fair.music.keptCountAtLastOpen", default: 0)
  }
}
