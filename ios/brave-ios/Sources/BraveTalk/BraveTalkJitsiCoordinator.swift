// Copyright 2022 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import Foundation
import UIKit

/// Music Browser: Brave Talk removed (App Review 2.5.19).
/// The Jitsi SDK is no longer linked; this type keeps its public API so call sites compile, but
/// never starts a call.
@MainActor public class BraveTalkJitsiCoordinator: Sendable {
  /// Whether or not the jitsi SDK integration is enabled
  static func isIntegrationEnabled(for prefs: PrefService) -> Bool {
    return prefs.isBraveTalkAvailable
  }

  public init(prefService: PrefService) {
    self.prefService = prefService
  }

  public enum AppLifetimeEvent {
    case continueUserActivity(
      NSUserActivity,
      restorationHandler: (([UIUserActivityRestoring]) -> Void)? = nil
    )
  }

  @discardableResult
  public static func sendAppLifetimeEvent(
    _ event: AppLifetimeEvent,
    prefService: PrefService
  ) -> Bool {
    return false
  }

  private let prefService: PrefService
  public var jitsiTranscriptProcessor: BraveTalkJitsiTranscriptProcessor? { nil }
  public var isBraveTalkInPiPMode: Bool { false }
  public var isCallActive: Bool { false }

  public var isIntegrationEnabled: Bool {
    Self.isIntegrationEnabled(for: prefService)
  }

  public func toggleMute() {}

  public enum KeyboardPressPhase {
    case began, changed, ended, cancelled
  }

  public func handleResponderPresses(presses: Set<UIPress>, phase: KeyboardPressPhase) {}

  public func launchNativeBraveTalk(
    for room: String,
    token: String,
    host: String,
    onEnterCall: @escaping () -> Void,
    onExitCall: @escaping () -> Void
  ) {}

  public func resetPictureInPictureBounds(_ bounds: CGRect) {}
}
