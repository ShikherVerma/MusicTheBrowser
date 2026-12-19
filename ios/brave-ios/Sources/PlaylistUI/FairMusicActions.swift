// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import SwiftUI

/// Fair Music Browser v2: the free sample page (DESIGN Q1). Its links stay hidden until the
/// page is live on the site.
enum FairMusicSample {
  static let isLive = false
  static let url = URL(string: "https://shikherverma.com/fairapps/fairmusicbrowser/sample")!
}

/// Fair Music Browser v2: Browse-side actions Music can trigger, from `PlaylistRootView.Delegate`.
struct FairMusicActions {
  var onFindMusic: (() -> Void)?
  var onOpenSettings: (() -> Void)?
}

private struct FairMusicActionsKey: EnvironmentKey {
  static let defaultValue = FairMusicActions()
}

extension EnvironmentValues {
  var fairMusicActions: FairMusicActions {
    get { self[FairMusicActionsKey.self] }
    set { self[FairMusicActionsKey.self] = newValue }
  }
}

/// Fair Music Browser v2: set by Browse before presenting Music so it opens on Now Playing
/// (the mini player in Browse, DESIGN 3.2). Read once by `PlaylistContentView`.
@MainActor public enum FairMusicLaunch {
  public static var opensNowPlaying = false
}
