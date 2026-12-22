// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import BraveShared
import Playlist
import PlaylistUI
import SwiftUI
import UIKit
import Web

// Fair Music Browser v2: the browser's entry points for the Browse redesign (DESIGN 3.5, 4.1,
// 4.2, 4.7). The views live in `FairBrowse/` and `Settings/Fair*`; this file only wires them.
extension BrowserViewController {

  /// Re-derives the address field's Keeping / Kept / Not kept for the selected tab.
  func refreshFairURLBarStatus() {
    guard let tab = tabManager.selectedTab else { return }
    updatePlaylistURLBar(
      tab: tab,
      state: tab.playlistItemState ?? .none,
      item: tab.playlistItem
    )
  }

  /// For the page-media lane (`PlaylistTabHelper`): a page's media played but nothing was kept.
  /// The browser applies the rules (user-started, audible, 10 s, once per page; protected once
  /// per site per session) and shows "Not kept" in the field and the toast.
  func fairPageMediaNotKept(
    tab: some TabState,
    isProtected: Bool,
    isUserStarted: Bool,
    isAudible: Bool,
    playedSeconds: TimeInterval
  ) {
    guard tab === tabManager.selectedTab else { return }
    fairBrowse.pageMediaNotKept(
      tab: tab,
      isProtected: isProtected,
      isUserStarted: isUserStarted,
      isAudible: isAudible,
      playedSeconds: playedSeconds
    )
  }

  /// For the page-media lane: the page's song ended. Asks for a rating at the third kept song
  /// if Music wasn't opened (DESIGN 4.8).
  func fairPageSongEnded() {
    fairBrowse.pageSongEnded()
  }

  // MARK: PlaylistTabHelperDelegate: the page's own playback (`PlaylistScript` "fairPlayback")

  /// One audio source at a time (DESIGN 3.2): a page that starts playing pauses the library.
  func pageMediaDidStartPlaying(tab: any TabState) {
    if let hold = tab.fairRestoredMediaHold {
      hold.pageStartedPlaying()
      return
    }
    guard tab === tabManager.selectedTab else { return }
    fairBrowse.pageMediaDidStartPlaying()
  }

  func pageMediaNotKept(tab: any TabState, event: PlaylistPageMediaEvent) {
    fairPageMediaNotKept(
      tab: tab,
      isProtected: event.isProtected,
      isUserStarted: event.isUserStarted,
      isAudible: event.isAudible,
      playedSeconds: event.playedSeconds
    )
  }

  func pageSongEnded(tab: any TabState) {
    guard tab === tabManager.selectedTab else { return }
    fairPageSongEnded()
  }

  /// Home and the page scroll clear of the dock above the address field (toast, hint, mini
  /// player) while it shows (UX r2). Before iOS 26 they already sit above the bars, so only the
  /// dock is inset; on iOS 26 `updateWebViewObscuredInsets()` adds it to the bars' insets.
  func updateFairDockInsetsBeforeIOS26() {
    let inset = fairBrowse.dockHeight
    activeNewTabPageViewController?.additionalSafeAreaInsets.bottom = inset
    guard let webViewProxy = tabManager.selectedTab?.webViewProxy,
      webViewProxy.obscuredInsets.bottom != inset
    else { return }
    webViewProxy.obscuredInsets.bottom = inset
    webViewProxy.scrollView?.verticalScrollIndicatorInsets.bottom = inset
  }

  /// Music closed: the mini player in Browse follows the player model that survived, if any.
  func fairMusicDidClose() {
    fairBrowse.musicDidClose()
    fairBrowse.refreshMiniPlayer()
    // Songs may have been deleted in Music: the record's label is the newest one left.
    FairMusicButtonModel.shared.refreshLabel()
  }

  /// Music's "Find music" (after Music closed): Home with the address field focused.
  func fairFindMusic() {
    if tabManager.selectedTab?.visibleURL?.isNewTabURL == true {
      focusURLBar()
    } else {
      openBlankNewTab(
        attemptLocationFieldFocus: true,
        isPrivate: privateBrowsingManager.isPrivateBrowsing
      )
    }
  }

  /// Settings, from Browse's More menu or Music's More menu (on the top presented controller).
  func presentFairSettings() {
    weak var spinner: SpinnerView?
    weak var settingsController: UIViewController?
    let profile = profileController.profile
    let shields = AdvancedShieldsSettings(
      profile: profile,
      tabManager: tabManager,
      feedDataSource: feedDataSource,
      debounceService: DebounceServiceFactory.get(profile: profile),
      braveShieldsSettings: BraveShieldsSettingsServiceFactory.get(profile: profile),
      httpsUpgradeService: HttpsUpgradeServiceFactory.get(profile: profile),
      historyAPI: profileController.historyAPI,
      serpMetrics: SerpMetricsServiceFactory.get(profile: profile),
      prefs: profile.prefs,
      p3aUtils: braveCore.p3aUtils,
      localState: braveCore.localState,
      rewards: rewards,
      braveStats: profileController.braveStats,
      webcompatReporterHandler: WebcompatReporter.ServiceFactory.get(profile: profile),
      clearDataCallback: { isLoading, _ in
        guard let view = settingsController?.view, view.window != nil else { return }
        if isLoading, spinner == nil {
          let newSpinner = SpinnerView()
          newSpinner.present(on: view)
          spinner = newSpinner
        } else if !isLoading {
          spinner?.dismiss()
          spinner = nil
        }
      }
    )
    let controller = UIHostingController(
      rootView: FairSettingsView(
        shields: shields,
        onDone: { [weak self] in
          self?.dismissFairSettings(settingsController)
        },
        onOpenURL: { [weak self] url in
          self?.settingsOpenURLInNewTab(url)
        },
        onUnlock: {
          guard let settingsController else { return }
          settingsController.present(FairUnlockView.hostingController(), animated: true)
        }
      )
    )
    controller.modalPresentationStyle = .pageSheet
    settingsController = controller

    var presenter: UIViewController = self
    while let presented = presenter.presentedViewController { presenter = presented }
    presenter.present(controller, animated: true)
  }

  private func dismissFairSettings(_ controller: UIViewController?) {
    controller?.presentingViewController?.dismiss(animated: true)
  }
}
