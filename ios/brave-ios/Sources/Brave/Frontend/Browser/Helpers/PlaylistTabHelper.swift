// Copyright (c) 2025 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import BraveShared
import Data
import OSLog
import Preferences
import UIKit
@_spi(ChromiumWebViewAccess) import Web

enum PlaylistItemAddedState {
  case none
  case newItem
  case existingItem
}

protocol PlaylistTabHelperDelegate: AnyObject {
  func updatePlaylistURLBar(
    tab: (any TabState)?,
    state: PlaylistItemAddedState,
    item: PlaylistInfo?
  )
  func showPlaylistAlert(tab: (any TabState)?, state: PlaylistItemAddedState, item: PlaylistInfo?)
  func showPlaylistOnboarding(tab: (any TabState)?)
  func autoAddToPlaylist(tab: (any TabState)?, item: PlaylistInfo)
  /// Music Browser: whether auto-add waits `PlaylistAutoAddGate.autoAddConfirmDelay`
  /// and skips player ads before saving (the browser), or hands detections over
  /// at once (the hidden loader that re-resolves saved pages).
  var confirmsAutoAdd: Bool { get }
  /// Fair Music Browser v2: the page's own media started being audible (DESIGN 3.2).
  func pageMediaDidStartPlaying(tab: any TabState)
  /// Fair Music Browser v2: the page's media played 10 s and the auto-add gate didn't keep it
  /// (DESIGN 4.2).
  func pageMediaNotKept(tab: any TabState, event: PlaylistPageMediaEvent)
  /// Fair Music Browser v2: a kept song ended on the page (DESIGN 4.8).
  func pageSongEnded(tab: any TabState)
}

// Fair Music Browser v2: only the browser reacts to the page's own playback; the hidden loader
// that re-resolves saved pages ignores it.
extension PlaylistTabHelperDelegate {
  func pageMediaDidStartPlaying(tab: any TabState) {}
  func pageMediaNotKept(tab: any TabState, event: PlaylistPageMediaEvent) {}
  func pageSongEnded(tab: any TabState) {}
}

extension TabDataValues {
  private struct PlaylistTabHelperKey: TabDataKey {
    static var defaultValue: PlaylistTabHelper?
  }
  var playlist: PlaylistTabHelper? {
    get { self[PlaylistTabHelperKey.self] }
    set { self[PlaylistTabHelperKey.self] = newValue }
  }
}

class PlaylistTabHelper: NSObject, TabObserver, PlaylistTabHelperBridge {
  weak var delegate: PlaylistTabHelperDelegate?
  private weak var tab: (any TabState)?
  private var url: URL?
  private let playlistExclusions = PlaylistExclusionsFactory.sharedPlaylistExclusions()
  private static let queue = DispatchQueue(label: "com.playlisthelper.queue", qos: .userInitiated)
  private var autoAddGate = PlaylistAutoAddGate()
  private var pendingAutoAddItem: PlaylistInfo?
  private var pendingAutoAddWork: DispatchWorkItem?
  // Fair Music Browser v2: what the gate kept, for the page-media lane.
  private var pageMediaTracker = PlaylistPageMediaTracker()
  /// Fair Music Browser: only media the user actually listened to is kept. Media that is merely
  /// on the page (preload, muted autoplay, a silent preview beside the song that plays) waits
  /// until that media itself plays audibly. Sources heard since this page loaded.
  private var heardMediaSources: Set<String> = []
  /// Whether any media on this page has played with sound (a muted preview hasn't).
  var hasHeardMedia: Bool { !heardMediaSources.isEmpty }
  /// Fair Music Browser: the watch page of a video player embedded in this page (a search
  /// result's player) whose song was kept or found kept; cleared when the page changes.
  private(set) var embeddedWatchPage: String?

  init(tab: some TabState, delegate: PlaylistTabHelperDelegate?) {
    self.tab = tab
    self.url = tab.visibleURL
    self.delegate = delegate
    super.init()
    tab.addObserver(self)

    let longPress = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
    longPress.delegate = self
    tab.view.addGestureRecognizer(longPress)
  }

  func isPlaylistBlocked(_ url: URL?) -> Bool {
    guard let url else { return false }
    if url.isPlaylistBlockedSiteURL { return true }
    guard FeatureList.kPlaylist.enabled else { return false }
    return !playlistExclusions.canResolvePageSrcLater(url)
  }

  /// Processes a detected media item, updating the URL bar and prompting the
  /// user as needed. Shared by the legacy `PlaylistScript` and the
  /// `PlaylistJavaScriptFeature`, both of which deliver the same payload.
  /// `frameURL` is the document of a subframe that detected the media; nil for the main frame.
  func processPlaylistInfo(item: PlaylistInfo?, frameURL: URL? = nil) {
    guard let tab = self.tab else { return }

    // If this URL is blocked from Playlist support, hide the add button.
    // YouTube swaps home/search/watch in-place, so also clear any prior state.
    let pageURL = tab.visibleURL ?? url
    // A watch page can preload the next track and reuse the same video for ads.
    // Only the audible reporter can identify the element that actually played. The same goes
    // for a watch player embedded in another page.
    if delegate?.confirmsAutoAdd == true,
      PlaylistInfo.isEmbeddedPlayer(frameURL) || PlaylistInfo.watchPage(pageURL) != nil
    {
      return
    }
    if isPlaylistBlocked(pageURL) {
      DispatchQueue.main.async { [weak self] in
        self?.delegate?.updatePlaylistURLBar(tab: tab, state: .none, item: nil)
      }
      return
    }

    guard var item = item, !item.src.isEmpty else {
      DispatchQueue.main.async { [weak self] in
        self?.delegate?.updatePlaylistURLBar(tab: tab, state: .none, item: nil)
      }
      return
    }

    if url?.baseDomain != "soundcloud.com", item.isInvisible {
      DispatchQueue.main.async { [weak self] in
        self?.delegate?.updatePlaylistURLBar(tab: tab, state: .none, item: nil)
      }
      return
    }

    // Copy the item but use the web-view's title and location instead, if available
    // This is due to a iFrames security
    item.pageSrc = tab.visibleURL?.absoluteString ?? item.pageSrc
    item.pageTitle = tab.title ?? item.pageTitle
    item.lastPlayedOffset = 0.0

    Self.queue.async { [weak self] in
      guard let self = self else { return }

      if item.duration <= 0.0 && !item.detected || item.src.isEmpty {
        DispatchQueue.main.async { [weak self] in
          self?.delegate?.updatePlaylistURLBar(tab: tab, state: .none, item: nil)
        }
        return
      }

      if URL(string: item.src) != nil {
        DispatchQueue.main.async { [weak self] in
          guard let self = self,
            let delegate = self.delegate
          else { return }

          // Fair Music Browser: one page can play many songs (album pages, players that keep one
          // <audio>). A saved page only means "this song" when the media is a stream (blob/data,
          // resolved from the page later) or the same media URL; another real media URL on the
          // same page is a new song.
          if PlaylistItem.itemExists(pageSrc: item.pageSrc)
            && (!delegate.confirmsAutoAdd || Self.isPageResolvedMedia(item.src)
              || PlaylistItem.itemExists(mediaSrc: item.src))
          {
            // Item already exists, so just update the database with new token or URL.
            // Music Browser: never write a player ad's media over a saved item.
            self.evaluateAdState { [weak self] isAdShowing in
              guard let self, let tab = self.tab else { return }
              if isAdShowing {
                self.delegate?.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)
              } else {
                self.updateItem(item, detected: item.detected)
              }
            }
          } else if item.detected {
            // Automatic Detection
            if Preferences.Playlist.autoAddDetectedMedia.value {
              // Music Browser: played media is saved, no offer step. Skip
              // media already saved under another page URL.
              if delegate.confirmsAutoAdd {
                self.confirmAutoAdd(item)
              } else if PlaylistItem.itemExists(mediaSrc: item.src) {
                delegate.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)
              } else {
                delegate.autoAddToPlaylist(tab: tab, item: item)
              }
            } else {
              delegate.updatePlaylistURLBar(tab: tab, state: .newItem, item: item)
              delegate.showPlaylistOnboarding(tab: tab)
            }
          } else {
            // Long-Press
            delegate.showPlaylistAlert(tab: tab, state: .newItem, item: item)
          }
        }
      }
    }
  }

  /// Music Browser: holds a detection for `PlaylistAutoAddGate.autoAddConfirmDelay`
  /// so a pre-roll ad, replaced by the real media, is never saved. Main thread.
  private func confirmAutoAdd(_ item: PlaylistInfo) {
    let candidate = PlaylistAutoAddGate.Candidate(src: item.src, pageSrc: item.pageSrc)
    // Keep the newest metadata (e.g. duration) even when the media is unchanged.
    pendingAutoAddItem = item
    if autoAddGate.receive(candidate) == .replacePending {
      scheduleAutoAddDeadline()
    }
  }

  private func scheduleAutoAddDeadline() {
    pendingAutoAddWork?.cancel()
    let work = DispatchWorkItem { [weak self] in
      self?.resolveAutoAddDeadline()
    }
    pendingAutoAddWork = work
    DispatchQueue.main.asyncAfter(
      deadline: .now() + PlaylistAutoAddGate.autoAddConfirmDelay,
      execute: work
    )
  }

  private func resolveAutoAddDeadline() {
    pendingAutoAddWork = nil
    guard tab != nil, let item = pendingAutoAddItem else {
      cancelPendingAutoAdd()
      return
    }
    guard heardMediaSources.contains(item.src) else {
      // Fair Music Browser: this media wasn't reported as heard since this URL loaded. Players
      // that change the URL per track (?track=N) play on without a new 'playing' event, so ask
      // the page whether this media sounds now.
      Self.evaluateAudiblePlayback(of: item.src, in: tab) { [weak self] isAudible in
        guard let self, self.pendingAutoAddWork == nil, self.pendingAutoAddItem?.src == item.src
        else { return }
        if isAudible {
          self.heardMediaSources.insert(item.src)
          self.resolveAutoAddDeadline()
        } else {
          self.scheduleAutoAddDeadline()
        }
      }
      return
    }
    let candidate = PlaylistAutoAddGate.Candidate(src: item.src, pageSrc: item.pageSrc)
    evaluateAdState { [weak self] isAdShowing in
      // A newer detection or a navigation may have arrived meanwhile.
      guard let self, let tab = self.tab, self.pendingAutoAddWork == nil,
        self.autoAddGate.pending == candidate, let item = self.pendingAutoAddItem
      else { return }
      let action = self.autoAddGate.resolveDeadline(
        currentPageSrc: tab.visibleURL?.absoluteString,
        isAdShowing: isAdShowing,
        existsByMediaSrc: PlaylistItem.itemExists(mediaSrc: item.src),
        existsByPageSrc: Self.isPageResolvedMedia(item.src)
          && PlaylistItem.itemExists(pageSrc: item.pageSrc)
      )
      // Fair Music Browser v2: a saved or already-saved song is kept for this page.
      self.pageMediaTracker.gateResolved(action, pageSrc: candidate.pageSrc)
      switch action {
      case .drop:
        self.pendingAutoAddItem = nil
      case .reschedule:
        self.scheduleAutoAddDeadline()
      case .markExisting:
        self.pendingAutoAddItem = nil
        self.delegate?.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)
      case .add:
        self.pendingAutoAddItem = nil
        self.delegate?.autoAddToPlaylist(tab: tab, item: item)
      }
    }
  }

  /// Fair Music Browser: media that is re-resolved from its page (MSE/blob streams such as video
  /// sites), so the page URL identifies the song.
  static func isPageResolvedMedia(_ src: String) -> Bool {
    src.hasPrefix("blob:") || src.hasPrefix("data:") || src.hasPrefix("mediasource:")
  }

  private func cancelPendingAutoAdd() {
    pendingAutoAddWork?.cancel()
    pendingAutoAddWork = nil
    pendingAutoAddItem = nil
    autoAddGate.cancel()
  }

  private func evaluateAdState(completion: @escaping (Bool) -> Void) {
    PlaylistTabHelper.evaluateAdState(in: tab, completion: completion)
  }

  /// Fair Music Browser: whether the main frame's media playing `src` is playing with sound now.
  static func evaluateAudiblePlayback(
    of src: String,
    in tab: (any TabState)?,
    completion: @escaping (Bool) -> Void
  ) {
    guard let tab else {
      completion(false)
      return
    }
    Task { @MainActor in
      let value = try? await tab.callAsyncJavaScript(
        """
        return [...document.querySelectorAll('audio,video')].some(m =>
          (m.currentSrc === src || m.src === src) && !m.paused && !m.muted && m.volume > 0);
        """,
        arguments: ["src": src],
        in: nil,
        contentWorld: .defaultClient
      )
      completion((value as? Bool) ?? false)
    }
  }

  /// Music Browser: whether `tab`'s player is showing an ad. The DOM is shared
  /// by every content world, so the isolated client world reads the page's
  /// classes without page scripts able to interfere. Calls back on main.
  static func evaluateAdState(in tab: (any TabState)?, completion: @escaping (Bool) -> Void) {
    guard let tab else {
      completion(false)
      return
    }
    tab.evaluateJavaScript(
      functionName: PlaylistAutoAddGate.adStateQuery,
      contentWorld: .defaultClient,
      asFunction: false
    ) { value, error in
      if let error {
        Logger.module.error("Error reading the player ad state: \(error.localizedDescription)")
      }
      let isAdShowing = (value as? Bool) ?? false
      DispatchQueue.main.async {
        completion(isAdShowing)
      }
    }
  }

  private func updateItem(_ item: PlaylistInfo, detected: Bool) {
    guard let tab = self.tab else { return }
    if detected {
      delegate?.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)
    }

    PlaylistItem.updateItem(item) { [weak self] in
      guard let self = self, let tab = self.tab else { return }

      // We need to use the Database version of this object
      // because when the fallback streamer updates the object, it uses the database ID.
      // When the download starts, it uses the database ID.
      // If we suddenly change the ID, downloads and updates get out of wack
      var item = item

      // Use the ID that it was saved as in the database, rather than the Javascript ID
      item.tagId = $0

      if detected, let delegate = self.delegate {
        delegate.updatePlaylistURLBar(tab: tab, state: .existingItem, item: item)
      }
    }
  }

  /// Queries the current playback time of the media element tagged with
  /// `nodeTag`
  func getCurrentTime(nodeTag: String, completion: @escaping (Double) -> Void) {
    guard let tab = self.tab else {
      completion(0.0)
      return
    }

    if FeatureList.kUseProfileWebViewConfiguration.enabled {
      guard let webView = BraveWebView.from(tab: tab) else {
        completion(0.0)
        return
      }
      webView.playlistCurrentTime(forTag: nodeTag) { currentTime in
        DispatchQueue.main.async {
          completion(currentTime)
        }
      }
      return
    }

    guard UUID(uuidString: nodeTag) != nil else {
      Logger.module.error("Unsanitized NodeTag.")
      completion(0.0)
      return
    }

    tab.evaluateJavaScript(
      functionName: "window.__firefox__.\(PlaylistScriptHandler.mediaCurrentTimeFromTag)",
      args: [nodeTag, PlaylistScriptHandler.scriptId],
      contentWorld: PlaylistScriptHandler.scriptSandbox,
      asFunction: true
    ) { value, error in

      if let error = error {
        Logger.module.error(
          "Error Retrieving Playlist Page Media Current Time: \(error.localizedDescription)"
        )
      }

      DispatchQueue.main.async {
        if let value = value as? Double {
          completion(value)
        } else {
          completion(0.0)
        }
      }
    }
  }

  /// A watch page's song played 10 s audibly. `frameURL` is the document of an embedded player
  /// that reported it (another page's video, reported with its own watch page); nil for the main
  /// frame.
  func confirmWatchPlayback(
    _ body: [String: Any],
    event: PlaylistPageMediaEvent,
    frameURL: URL? = nil
  ) {
    guard let tab, let delegate, delegate.confirmsAutoAdd,
      Preferences.Playlist.autoAddDetectedMedia.value, !isPlaylistBlocked(tab.visibleURL),
      event.kind == .played, event.isAudible, !event.isProtected,
      event.playedSeconds >= PlaylistAutoAddGate.autoAddConfirmDelay,
      var item = PlaylistInfo.from(dictionary: body), !item.src.isEmpty,
      let scheme = URL(string: item.src)?.scheme, ["https", "blob"].contains(scheme),
      let canonical = PlaylistInfo.watchPage(
        frameURL == nil ? tab.visibleURL : URL(string: item.pageSrc)
      ),
      frameURL == nil || PlaylistInfo.isEmbeddedPlayer(frameURL),
      PlaylistInfo.watchPage(URL(string: item.pageSrc)) == canonical
    else { return }
    item.pageSrc = canonical
    if frameURL != nil {
      embeddedWatchPage = canonical
    }
    if let existing = PlaylistItem.savedWatchItem(canonicalPage: canonical) {
      if body["hasQueueCredit"] as? Bool == true, let uuid = existing.uuid,
        existing.name != item.name
      {
        PlaylistItem.updateWatchName(uuid: uuid, name: item.name)
      }
      delegate.updatePlaylistURLBar(
        tab: tab, state: .existingItem, item: PlaylistInfo(item: existing)
      )
    } else {
      delegate.autoAddToPlaylist(tab: tab, item: item)
    }
    pageMediaTracker.gateResolved(.add, pageSrc: tab.visibleURL?.absoluteString ?? canonical)
  }

  /// Receives a media item detected by `PlaylistJavaScriptFeature`. The payload
  /// mirrors `PlaylistInfo` so it can be processed identically to the legacy
  /// `PlaylistScript` messages.
  func onMediaDetected(_ info: [String: Any]) {
    processPlaylistInfo(item: PlaylistInfo.from(dictionary: info))
  }

  /// Fair Music Browser v2: the page's own playback from the legacy `PlaylistScript` (DESIGN
  /// 3.2, 4.2). "Not kept" goes to the browser only when the auto-add gate holds no detection and
  /// kept nothing for the page; the browser applies the user-started, audible and 10 s rules.
  /// Main thread.
  func processPageMediaEvent(_ event: PlaylistPageMediaEvent) {
    guard let tab, let delegate else { return }
    let pageSrc = tab.visibleURL?.absoluteString
    switch event.kind {
    case .playing:
      if let mediaSrc = event.mediaSrc, !mediaSrc.isEmpty {
        heardMediaSources.insert(mediaSrc)
      }
      delegate.pageMediaDidStartPlaying(tab: tab)
    case .played:
      guard
        pageMediaTracker.shouldReportNotKept(
          pageSrc: pageSrc,
          isGatePending: autoAddGate.pending != nil
        )
      else { return }
      delegate.pageMediaNotKept(tab: tab, event: event)
    case .ended:
      guard
        pageMediaTracker.isKeptSongEnd(
          pageSrc: pageSrc,
          itemState: tab.playlistItemState ?? .none
        )
      else { return }
      delegate.pageSongEnded(tab: tab)
    }
  }

  // MARK: - TabObserver

  func tabDidCreateWebView(_ tab: some TabState) {
    if FeatureList.kUseProfileWebViewConfiguration.enabled {
      BraveWebView.from(tab: tab)?.setPlaylistHelper(self)
    }
  }

  func tabDidUpdateURL(_ tab: some TabState) {
    // Fair Music Browser: a fragment-only change is the same page; keep what was heard.
    let samePage = url?.withoutFragment == tab.visibleURL?.withoutFragment
    url = tab.visibleURL
    if autoAddGate.pageDidChange(to: tab.visibleURL?.absoluteString) {
      cancelPendingAutoAdd()
    }
    pageMediaTracker.pageDidChange(to: tab.visibleURL?.absoluteString)
    if !samePage {
      heardMediaSources.removeAll()
      embeddedWatchPage = nil
      noteMediaSoundingOnNewAddress(tab)
    }
    delegate?.updatePlaylistURLBar(tab: tab, state: .none, item: nil)
  }

  /// Fair Music Browser: a page can change its address while its song plays on (a player site
  /// moving to the song's own address, or on to its next song after the next song started). No
  /// new "playing" comes for media that never stopped, so the media sounding on the new address
  /// is heard there, and the browser follows it as a page song that started playing.
  private func noteMediaSoundingOnNewAddress(_ tab: some TabState) {
    let pageURL = tab.visibleURL?.withoutFragment
    Task { @MainActor [weak self] in
      let sources =
        try? await tab.callAsyncJavaScript(
          """
          return [...document.querySelectorAll('audio,video')]
            .filter(m => !m.paused && !m.muted && m.volume > 0)
            .map(m => m.currentSrc || m.src).filter(Boolean);
          """,
          arguments: [:],
          in: nil,
          contentWorld: .defaultClient
        ) as? [String]
      guard let self, let sources, !sources.isEmpty, self.url?.withoutFragment == pageURL
      else { return }
      self.heardMediaSources.formUnion(sources)
      self.delegate?.pageMediaDidStartPlaying(tab: tab)
    }
  }

  func tabWillBeDestroyed(_ tab: some TabState) {
    cancelPendingAutoAdd()
    tab.removeObserver(self)
  }

  @objc private func longPressed(_ gestureRecognizer: UILongPressGestureRecognizer) {
    if gestureRecognizer.state == .began,
      let tab,
      Preferences.Playlist.enableLongPressAddToPlaylist.value
    {

      // If this URL is blocked from Playlist support, do nothing
      if isPlaylistBlocked(tab.visibleURL) {
        return
      }

      let touchPoint = gestureRecognizer.location(in: tab.view)

      if FeatureList.kUseProfileWebViewConfiguration.enabled {
        BraveWebView.from(tab: tab)?.playlistLongPressed(at: touchPoint)
        return
      }

      tab.evaluateJavaScript(
        functionName: "window.__firefox__.\(PlaylistScriptHandler.playlistLongPressed)",
        args: [touchPoint.x, touchPoint.y, PlaylistScriptHandler.scriptId],
        contentWorld: PlaylistScriptHandler.scriptSandbox,
        asFunction: true
      ) { _, error in
        if let error = error {
          Logger.module.error("Error executing onLongPressActivated: \(error.localizedDescription)")
        }
      }
    }
  }
}

extension PlaylistTabHelper: UIGestureRecognizerDelegate {
  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    if otherGestureRecognizer.isKind(of: UILongPressGestureRecognizer.self) {
      return true
    }
    return false
  }

  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    return false
  }
}
