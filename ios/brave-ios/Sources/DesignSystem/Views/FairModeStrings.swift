// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Fair Music Browser v3: Browse has one Music button (the record) and Music has a "‹ Browse"
// button, in place of the old Browse | Music switch. Their words keep the switch's translations.
public enum FairModeStrings {
  /// Songs kept while Browse showed, since Music was last opened. Browse raises it when a song is
  /// kept; opening Music resets it. The Music button shows it as "+N".
  public static let unseenKeptCountKey = "fairMusic.unseenKeptCount"

  public static let browse = NSLocalizedString(
    "FairMusic.mode.browse",
    tableName: "FairMusic",
    bundle: .module,
    value: "Browse",
    comment: "Button in Music that goes back to the web browser."
  )
  public static let music = NSLocalizedString(
    "FairMusic.mode.music",
    tableName: "FairMusic",
    bundle: .module,
    value: "Music",
    comment: "Accessibility label of the record button in Browse that opens the kept songs."
  )
  public static let keptBadge = NSLocalizedString(
    "FairMusic.mode.music.badge.a11y",
    tableName: "FairMusic",
    bundle: .module,
    value: "New songs kept",
    comment: "VoiceOver addition on the Music button while it shows the +N tag."
  )
}
