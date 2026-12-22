// Copyright 2021 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveShared
import BraveUI
import Data
import Foundation
import Growth
import Onboarding
import Playlist
import PlaylistUI
import Preferences
import Shared
import SwiftUI
import UIKit
import Web
import os.log

extension BrowserViewController: PlaylistTabHelperDelegate {
  static var didShowStorageFullWarning = false
  /// Music Browser: wait out pre-roll ads before saving played media.
  var confirmsAutoAdd: Bool { true }

  func createPlaylistPopover(item: PlaylistInfo, tab: (any TabState)?) -> PopoverController {

    let folderName =
      PlaylistItem.getItem(uuid: item.tagId)?.playlistFolder?.title
      ?? Strings.Playlist.defaultPlaylistTitle

    return PopoverController(
      content: PlaylistPopoverView(folderName: folderName) { [weak self, weak tab] action in
        guard let self = self,
          let selectedTab = tab,
          let item = selectedTab.playlistItem
        else {
          return
        }
        // Dismiss popover
        UIImpactFeedbackGenerator(style: .medium).vibrate()

        self.dismiss(animated: true) {
          switch action {
          case .openPlaylist:
            DispatchQueue.main.async { [self] in
              if let tab, let playlist = tab.playlist {
                playlist.getCurrentTime(nodeTag: item.tagId) {
                  [weak self] currentTime in
                  self?.openPlaylist(tab: tab, item: item, playbackOffset: currentTime)
                }
              } else {
                self.openPlaylist(tab: tab, item: item, playbackOffset: 0.0)
              }
            }
          case .changeFolders:
            guard let item = PlaylistItem.getItem(uuid: item.tagId) else { return }
            let controller = PlaylistChangeFoldersViewController(item: item)
            self.present(controller, animated: true)
          case .timedOut:
            // Just dismisses
            break
          }
        }
      },
      autoLayoutConfiguration: .phoneWidth
    )
  }

  func updatePlaylistURLBar(
    tab: (any TabState)?,
    state: PlaylistItemAddedState,
    item: PlaylistInfo?
  ) {
    // `tab` is nil when closed, along with the `.none` state and nil `item`
    guard let tab = tab else { return }

    // A watch song belongs to the page showing it: the watch page itself, or the page with its
    // embedded player.
    if let item, let watch = PlaylistInfo.watchPage(URL(string: item.pageSrc)),
      watch != PlaylistInfo.watchPage(tab.visibleURL), watch != tab.playlist?.embeddedWatchPage
    { return }
    if tab === tabManager.selectedTab {
      tab.playlistItemState = state
      tab.playlistItem = item

      let browsers = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
        .compactMap({ $0.browserViewController })
      browsers.forEach { browser in
        browser.openInPlayListActivity(info: state == .existingItem ? item : nil)
        browser.addToPlayListActivity(
          info: state == .newItem ? item : nil,
          itemDetected: state == .newItem
        )

        // Fair Music Browser v2: the field shows the page song's Keeping / Kept / Not kept on
        // every page, not only Brave's list of video sites.
        browser.toolbarState.playlistButtonState = browser.fairBrowse.urlBarState(
          for: state,
          item: item,
          pageURL: tab.visibleURL
        )
        browser.fairBrowse.pageDidChange()
      }
    }
  }

  func showPlaylistAlert(tab: (any TabState)?, state: PlaylistItemAddedState, item: PlaylistInfo?) {
    let style: UIAlertController.Style =
      UIDevice.current.userInterfaceIdiom == .pad ? .alert : .actionSheet
    let alert = UIAlertController(
      title: Strings.PlayList.addToPlayListAlertTitle,
      message: Strings.PlayList.addToPlayListAlertDescription,
      preferredStyle: style
    )

    alert.addAction(
      UIAlertAction(
        title: Strings.PlayList.addToPlayListAlertTitle,
        style: .default,
        handler: { [unowned self] _ in
          // Update playlist with new items..

          guard let item = item else { return }
          self.addToPlaylist(item: item) { [weak self] addedToPlaylist in
            guard let self = self else { return }

            UIImpactFeedbackGenerator(style: .medium).vibrate()

            if addedToPlaylist {
              DispatchQueue.main.async { [self] in
                self.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)

                let popover = self.createPlaylistPopover(item: item, tab: tab)
                popover.present(from: self.topToolbar.locationView.playlistButton, on: self)
              }
            }
          }
        }
      )
    )
    alert.addAction(UIAlertAction(title: Strings.cancelButtonTitle, style: .cancel, handler: nil))
    present(alert, animated: true, completion: nil)
  }

  func showPlaylistOnboarding(tab: (any TabState)?) {
    // Do NOT show the playlist onboarding popup if the tab isn't visible

    guard Preferences.Playlist.enablePlaylistURLBarButton.value,
      let selectedTab = tabManager.selectedTab,
      selectedTab === tab,
      selectedTab.playlistItemState != PlaylistItemAddedState.none
    else {
      return
    }

    let shouldShowOnboarding =
      tab?.visibleURL?.isPlaylistSupportedSiteURL == true
      && tab?.playlist?.isPlaylistBlocked(tab?.visibleURL) == false

    if shouldShowOnboarding {
      if Preferences.Playlist.addToPlaylistURLBarOnboardingCount.value < 2,
        shouldShowPlaylistOnboardingThisSession,
        presentedViewController == nil
      {
        Preferences.Playlist.addToPlaylistURLBarOnboardingCount.value += 1

        topToolbar.layoutIfNeeded()
        view.layoutIfNeeded()

        // Ensure url bar is expanded before presenting a popover on it
        toolbarVisibilityViewModel.toolbarState = .expanded

        DispatchQueue.main.async { [self, weak tab] in
          let model = OnboardingPlaylistModel()
          let popover = PopoverController(content: OnboardingPlaylistView(model: model))
          popover.previewForOrigin = .init(
            view: self.topToolbar.locationView.playlistButton,
            action: { popover in
              guard let item = tab?.playlistItem else {
                popover.dismissPopover()
                return
              }
              popover.previewForOrigin = nil
              self.addToPlaylist(item: item) { didAddItem in
                let folderName = PlaylistItem.getItem(uuid: item.tagId)?.playlistFolder?.title ?? ""
                model.step = .completed(folderName: folderName)
              }
            }
          )
          popover.present(from: self.topToolbar.locationView.playlistButton, on: self)

          model.onboardingCompleted = { [weak popover] in
            popover?.dismissPopover()
            self.openPlaylist(tab: tab, item: tab?.playlistItem)
          }
        }

        shouldShowPlaylistOnboardingThisSession = false
      }
    }
  }

  /// Music Browser: silently add a detected media item and start its
  /// offline download. No onboarding, no popover, no prompt.
  func autoAddToPlaylist(tab: (any TabState)?, item: PlaylistInfo) {
    // Fair Music Browser v2: "Keeping in Music…", then "Kept in Music" when the copy completes.
    var item = item
    // Fair Music Browser: a page that keeps one media element for many songs reuses its tag;
    // each kept song needs its own id (downloads and the player key on it).
    if PlaylistItem.itemExists(uuid: item.tagId) {
      item.tagId = UUID().uuidString
    }
    fairBrowse.willAutoAdd(item)
    addToPlaylist(item: item) { [weak self] didAddItem in
      guard let self = self else { return }
      DispatchQueue.main.async {
        self.fairBrowse.didAutoAdd(item, added: didAddItem)
        guard didAddItem else { return }
        self.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)
      }
    }
  }

  func openPlaylist(tab: (any TabState)?, item: PlaylistInfo?) {
    if !profileController.profile.prefs.isPlaylistAvailable {
      return
    }
    if let item, let tab, let playlist = tab.playlist {
      playlist.getCurrentTime(nodeTag: item.tagId) {
        [weak self] currentTime in
        self?.openPlaylist(
          tab: tab,
          item: item,
          playbackOffset: currentTime
        )
      }
    } else {
      openPlaylist(
        tab: tab,
        item: item,
        playbackOffset: 0.0
      )
    }
  }

  private func openPlaylist(
    tab: (any TabState)?,
    item: PlaylistInfo?,
    playbackOffset: Double
  ) {
    if !profileController.profile.prefs.isPlaylistAvailable {
      return
    }
    let playlistController = PlaylistCoordinator.shared.getPlaylistController(
      tab: tab,
      profile: profileController.profile,
      initialItem: item,
      initialItemPlaybackOffset: playbackOffset
    )

    // Fair Music Browser v2: opening Music clears the toast and the Music segment's badge.
    fairBrowse.musicWillOpen()

    // Donate Open Playlist Activity for suggestions
    let openPlaylist = ActivityShortcutManager.shared.createShortcutActivity(type: .openPlayList)
    self.userActivity = openPlaylist
    openPlaylist.becomeCurrent()
    PlaylistP3A.recordUsage()

    present(playlistController, animated: true)
  }

  /// Starts the offline copy of a saved song. A stream that only exists inside its page (a `blob:`
  /// URL) is found again on that page by a hidden web view first. When no copy can start, Browse
  /// says the song isn't kept instead of "Keeping" forever.
  func startKeepingCopy(of item: PlaylistInfo) {
    guard let url = URL(string: item.src), url.scheme == "blob" else {
      PlaylistManager.shared.autoDownload(item: item)
      return
    }
    Task { @MainActor [self] in
      let mediaStreamer = PlaylistMediaStreamer(
        playerView: self.view,
        webLoaderFactory: LivePlaylistWebLoaderFactory(
          profile: self.profileController.profile
        )
      )
      guard let newItem = try? await mediaStreamer.loadMediaStreamingAsset(item),
        PlaylistManager.shared.canAutoDownload(item: newItem)
      else {
        self.fairBrowse.keepDidNotStart(item)
        return
      }
      PlaylistManager.shared.autoDownload(item: newItem)
    }
  }

  func addToPlayListActivity(info: PlaylistInfo?, itemDetected: Bool) {
    if info == nil {
      addToPlayListActivityItem = nil
    } else {
      addToPlayListActivityItem = (enabled: itemDetected, item: info)
    }
  }

  func openInPlayListActivity(info: PlaylistInfo?) {
    if info == nil {
      openInPlaylistActivityItem = nil
    } else {
      openInPlaylistActivityItem = (enabled: true, item: info)
    }
  }

  func addToPlaylist(
    item: PlaylistInfo,
    folderUUID: String? = nil,
    isUndoRemove: Bool = false,
    completion: ((_ didAddItem: Bool) -> Void)? = nil
  ) {
    PlaylistP3A.recordUsage()
    // Music Browser: page rewrites can produce a new tag while a media save is in flight.
    let watchPage = PlaylistInfo.watchPage(URL(string: item.pageSrc))
    let reservationID = watchPage.map { "page:" + $0 }
      ?? (item.src.isEmpty ? "page:" + item.pageSrc : "media:" + item.src)

    let addItemToPlaylist = {
      [weak self] (
        item: PlaylistInfo,
        folderUUID: String?,
        completion: ((_ didAddItem: Bool) -> Void)?
      ) in
      PlaylistItem.addItem(item, folderUUID: folderUUID, cachedData: nil) {
        // Fair Music Browser: a new song holds its free slot while its copy is made.
        let created = PlaylistItem.itemExists(uuid: item.tagId)
        if !isUndoRemove {
          FairSaveCount.shared.finish(id: reservationID, itemID: created ? item.tagId : nil)
        }
        guard let self, created else {
          completion?(false)
          return
        }

        self.startKeepingCopy(of: item)

        self.updatePlaylistURLBar(
          tab: self.tabManager.selectedTab,
          state: .existingItem,
          item: item
        )
        completion?(true)
      }
    }

    Task { @MainActor [self] in
      // Music Browser: dedupe before the count gate, including menu/toolbar adds.
      if PlaylistItem.itemExists(uuid: item.tagId)
        || PlaylistItem.itemExists(pageSrc: item.pageSrc)
        || (watchPage == nil && PlaylistItem.itemExists(mediaSrc: item.src))
      {
        updatePlaylistURLBar(tab: tabManager.selectedTab, state: .existingItem, item: item)
        completion?(false)
        return
      }
      if !isUndoRemove {
        let saves = FairSaveCount.shared
        if saves.isPending(id: reservationID) { completion?(false); return }
        guard saves.reserve(id: reservationID, unlocked: FairUnlock.shared.isUnlocked) else {
          updatePlaylistURLBar(tab: tabManager.selectedTab, state: .newItem, item: item)
          let presentsUnlock =
            view.window != nil && UIApplication.shared.applicationState == .active
            && presentedViewController?.isBeingDismissed != true
            && FairUnlock.shared.shouldPresentAfterRefusedSave()
          if presentsUnlock { presentFairUnlock(refusedTitle: item.name) }
          // Fair Music Browser v2: otherwise "Free songs used up", once a session.
          fairBrowse.didRefuseForLimit(songTitle: item.name, presentedUnlock: presentsUnlock)
          completion?(false)
          return
        }
      }
      // Music Browser: never warn about storage before an automatic save.
      let shouldWarnAboutStorage = false

      if shouldWarnAboutStorage, self.view.window != nil {
        BrowserViewController.didShowStorageFullWarning = true
        let alert = UIAlertController(
          title: Strings.PlayList.playlistDiskSpaceWarningTitle,
          message: Strings.PlayList.playlistDiskSpaceWarningMessage,
          preferredStyle: .alert
        )

        alert.addAction(
          UIAlertAction(
            title: Strings.PlayList.playlistDiskSpaceAddAnywayButtonTitle,
            style: .default,
            handler: { [weak self] _ in
              guard let self = self else { return }
              self.openInPlaylistActivityItem = (enabled: true, item: item)
              self.addToPlayListActivityItem = nil

              AppReviewManager.shared.processSubCriteria(for: .numberOfPlaylistItems)
              addItemToPlaylist(item, folderUUID, completion)
            }
          )
        )

        alert.addAction(
          UIAlertAction(
            title: Strings.cancelButtonTitle,
            style: .cancel,
            handler: { _ in
              if !isUndoRemove { FairSaveCount.shared.finish(id: reservationID, itemID: nil) }
              completion?(false)
            }
          )
        )

        // Sometimes the MENU controller is being displayed and cannot present the alert
        // So we need to ask it to present the alert
        (presentedViewController ?? self).present(alert, animated: true, completion: nil)
      } else {
        openInPlaylistActivityItem = (enabled: true, item: item)
        addToPlayListActivityItem = nil

        AppReviewManager.shared.processSubCriteria(for: .numberOfPlaylistItems)
        addItemToPlaylist(item, folderUUID, completion)
      }
    }
  }
}

extension BrowserViewController {
  // Music Browser: explicit About/toolbar access is never rate-limited.
  // Fair Music Browser v2: `refusedTitle` names the song the limit just refused.
  func presentFairUnlock(refusedTitle: String? = nil) {
    guard !FairUnlock.shared.isUnlocked else { return }
    let controller = FairUnlockView.hostingController(refusedTitle: refusedTitle)
    var presenter: UIViewController = self
    while let presented = presenter.presentedViewController { presenter = presented }
    guard !presenter.isBeingDismissed else { return }
    presenter.present(controller, animated: true)
  }

  func openPlaylistSettingsMenu() {
    let playlistSettings = PlaylistSettingsViewController()
    let navigationController = UINavigationController(rootViewController: playlistSettings)
    self.present(navigationController, animated: true)
  }
}
