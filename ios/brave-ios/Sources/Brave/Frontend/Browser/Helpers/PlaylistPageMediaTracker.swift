// Copyright (c) 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Fair Music Browser v2: the page's own playback, as `PlaylistScript` reports it in a
/// `"fairPlayback"` message (DESIGN 3.2, 4.2).
struct PlaylistPageMediaEvent: Equatable {
  enum Kind: String {
    /// Media started being audible.
    case playing
    /// Media played 10 s audibly, outside a player ad. Sent once per media source.
    case played
    /// Media that sent `played` ended.
    case ended
  }

  var kind: Kind
  /// The element has EME media keys or asked for them.
  var isProtected: Bool
  /// The frame had a user gesture before the report.
  var isUserStarted: Bool
  /// Not muted and volume above 0.
  var isAudible: Bool
  /// Audible seconds played outside a player ad.
  var playedSeconds: TimeInterval
  /// The media's current source, so the browser keeps only media that itself was heard.
  var mediaSrc: String?

  init(
    kind: Kind,
    isProtected: Bool,
    isUserStarted: Bool,
    isAudible: Bool,
    playedSeconds: TimeInterval,
    mediaSrc: String? = nil
  ) {
    self.kind = kind
    self.isProtected = isProtected
    self.isUserStarted = isUserStarted
    self.isAudible = isAudible
    self.playedSeconds = playedSeconds
    self.mediaSrc = mediaSrc
  }

  /// Nil for every other `PlaylistScript` message (detected items, ready states).
  init?(scriptMessageBody body: [String: Any]) {
    guard let name = body["fairPlayback"] as? String, let kind = Kind(rawValue: name) else {
      return nil
    }
    self.init(
      kind: kind,
      isProtected: body["isProtected"] as? Bool ?? false,
      isUserStarted: body["isUserStarted"] as? Bool ?? false,
      isAudible: body["isAudible"] as? Bool ?? false,
      playedSeconds: body["playedSeconds"] as? Double ?? 0,
      mediaSrc: body["mediaSrc"] as? String
    )
  }
}

/// Fair Music Browser v2: whether a page's played media was kept, from `PlaylistAutoAddGate`'s
/// point of view. A detection the gate still holds, or one it saved or found saved for the page,
/// counts as kept; the browser's own item state covers the rest. It never changes the gate.
struct PlaylistPageMediaTracker: Equatable {
  /// The page whose detected media the gate saved or found saved.
  private(set) var keptPageSrc: String?

  /// The gate resolved a deadline for the item on `pageSrc`.
  mutating func gateResolved(_ action: PlaylistAutoAddGate.DeadlineAction, pageSrc: String) {
    switch action {
    case .add, .markExisting:
      keptPageSrc = pageSrc
    case .drop, .reschedule:
      break
    }
  }

  /// Forgets the kept page once the tab shows another page.
  mutating func pageDidChange(to pageSrc: String?) {
    if keptPageSrc != pageSrc {
      keptPageSrc = nil
    }
  }

  /// Whether media that played on `pageSrc` goes to the browser as "not kept". While the gate
  /// holds a detection the song is still being decided, and once saved it is kept.
  func shouldReportNotKept(pageSrc: String?, isGatePending: Bool) -> Bool {
    guard let pageSrc, !isGatePending else { return false }
    return keptPageSrc != pageSrc
  }

  /// Whether the media that ended on `pageSrc` was a kept song.
  func isKeptSongEnd(pageSrc: String?, itemState: PlaylistItemAddedState) -> Bool {
    guard let pageSrc else { return false }
    return keptPageSrc == pageSrc || itemState == .existingItem
  }
}
