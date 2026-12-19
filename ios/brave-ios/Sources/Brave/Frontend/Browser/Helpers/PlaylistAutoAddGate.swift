// Copyright (c) 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Music Browser: decides when an auto-detected media item may be saved, so a
/// pre-roll ad is never kept. One detection per tab waits
/// `autoAddConfirmDelay`; at the deadline it is saved only if the tab still
/// shows its page and no player ad is showing.
struct PlaylistAutoAddGate: Equatable {
  /// Seconds a detection must survive before it is saved.
  static let autoAddConfirmDelay: TimeInterval = 10

  /// JavaScript that is true while a YouTube-style player shows an ad.
  static let adStateQuery = "!!document.querySelector('.ad-showing, .ad-interrupting')"

  struct Candidate: Equatable {
    var src: String
    var pageSrc: String
  }

  enum DetectionAction: Equatable {
    /// Same media as the pending item: keep its deadline.
    case ignore
    /// No pending item, or different media: restart the wait with this one.
    case replacePending
  }

  enum DeadlineAction: Equatable {
    /// The tab left the item's page: forget it.
    case drop
    /// A player ad is showing: wait another `autoAddConfirmDelay`.
    case reschedule
    /// Already saved under its media or page URL: only show it as saved.
    case markExisting
    /// Save it.
    case add
  }

  private(set) var pending: Candidate?

  mutating func receive(_ candidate: Candidate) -> DetectionAction {
    if pending == candidate {
      return .ignore
    }
    pending = candidate
    return .replacePending
  }

  mutating func resolveDeadline(
    currentPageSrc: String?,
    isAdShowing: Bool,
    existsByMediaSrc: Bool,
    existsByPageSrc: Bool
  ) -> DeadlineAction {
    guard let pending, currentPageSrc == pending.pageSrc else {
      self.pending = nil
      return .drop
    }
    if isAdShowing {
      return .reschedule
    }
    self.pending = nil
    return existsByMediaSrc || existsByPageSrc ? .markExisting : .add
  }

  /// Forgets the pending item if the tab now shows another page. Returns
  /// whether it was forgotten.
  mutating func pageDidChange(to pageSrc: String?) -> Bool {
    guard let pending, pending.pageSrc != pageSrc else { return false }
    self.pending = nil
    return true
  }

  mutating func cancel() {
    pending = nil
  }
}
