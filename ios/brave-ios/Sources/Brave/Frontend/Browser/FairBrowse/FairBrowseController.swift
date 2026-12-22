// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveShared
import Combine
import Data
import DesignSystem
import Playlist
import PlaylistUI
import Strings
import SwiftUI
import UIKit
import Web

/// Fair Music Browser v2: why the page's song isn't kept (the address field's "Not kept").
enum FairNotKeptReason: Equatable {
  /// The site protects its stream (EME).
  case protected
  /// A song played but no item was kept, and the reason isn't known.
  case unsure
  /// The free songs are used up.
  case limit
  /// The copy failed (the connection dropped).
  case failed
}

/// Fair Music Browser v2: the Browse side of "what you play is kept" (DESIGN 3.5, 4.1b, 4.2).
/// It owns the dock above the address field (the kept toast, the search hint and the mini
/// player's slot), follows Brave's Playlist downloads for the songs Browse keeps, and decides the
/// address field's Keeping / Kept / Not kept status.
@MainActor
final class FairBrowseController {
  /// The free sample song page (DESIGN Q1). Until it is live the first-run button is hidden and
  /// the empty address field takes the blue instead.
  static let samplePageLive = true
  static let samplePageURL = URL(
    string: "https://shikherverma.com/fairapps/fairmusicbrowser/listen/"
  )!

  let dock: FairBrowseDock
  private weak var browser: BrowserViewController?
  private var dockBottomConstraint: NSLayoutConstraint?
  private var cancellables: Set<AnyCancellable> = []

  /// Songs Browse started keeping this session, by Playlist item ID, until the copy ends.
  private var keepingItems: [String: PlaylistInfo] = [:]
  /// Songs whose copy failed this session; cleared on Try again.
  private var failedItemIDs: Set<String> = []
  /// "Not kept" for the page it happened on; cleared when the tab leaves that page.
  private var notKept: (pageURL: String, reason: FairNotKeptReason)?
  /// Pages that already showed the "Not kept from this page" fallback (once per page).
  private var notKeptToastPages: Set<String> = []
  /// Sites that already showed the protected-stream toast (once per site per session).
  private var protectedToastSites: Set<String> = []
  private var didShowLimitToastThisSession = false
  /// Kept songs whose Music badge waits for the toast to hide (DESIGN 3.5, UX r2 #2).
  private var pendingKeptBadges = 0
  private var isSearchHintPending = false
  private var isSearchHintDismissed = false
  private var miniPlayerHost: UIHostingController<FairMiniPlayer>?
  private let musicButton = FairMusicButtonModel.shared
  private weak var miniPlayerModel: PlayerModel?
  /// A page started playing, so the library paused and the mini player hides until Music is
  /// next opened (DESIGN 3.2).
  private var isMiniPlayerYieldedToPage = false

  init() {
    dock = FairBrowseDock()
  }

  // MARK: - Setup

  func install(in browser: BrowserViewController, above footer: UIView) {
    self.browser = browser
    dock.translatesAutoresizingMaskIntoConstraints = false
    browser.view.insertSubview(dock, aboveSubview: footer)
    NSLayoutConstraint.activate([
      dock.leadingAnchor.constraint(equalTo: browser.view.leadingAnchor),
      dock.trailingAnchor.constraint(equalTo: browser.view.trailingAnchor),
    ])
    dock.toast.attach(to: browser)
    dock.toast.model.onAction = { [weak self] action, kind in
      self?.toastAction(action, kind: kind)
    }
    dock.toast.model.onTapBody = { [weak self] kind in
      guard let item = kind.item else { return }
      self?.openMusic(item)
    }
    // The Music badge appears once the toast has gone (DESIGN 3.5, UX r2 #2).
    dock.toast.onDidHide = { [weak self] in
      self?.flushKeptBadges()
    }
    dock.searchHint.onClose = { [weak self] in
      self?.isSearchHintDismissed = true
      self?.isSearchHintPending = false
      self?.updateSearchHint()
    }
    dock.onContentSizeChange = { [weak self] in
      self?.updateSearchHint()
    }
    // Home and the page re-inset when the dock grows or shrinks (UX r2).
    dock.onHeightChange = { [weak browser] in
      browser?.view.setNeedsLayout()
    }

    PlaylistManager.shared.downloadProgressUpdated
      .receive(on: DispatchQueue.main)
      .sink { [weak self] update in
        self?.downloadProgressUpdated(id: update.id, percentComplete: update.percentComplete)
      }
      .store(in: &cancellables)
    PlaylistManager.shared.downloadStateChanged
      .receive(on: DispatchQueue.main)
      .sink { [weak self] change in
        self?.downloadStateChanged(id: change.id, state: change.state, error: change.error)
      }
      .store(in: &cancellables)
  }

  /// Docks above the address field: the bottom bar's field, or the footer when the field is on
  /// top (landscape, iPad).
  func layoutDock(bottomAnchor: NSLayoutYAxisAnchor) {
    guard dock.superview != nil else { return }
    dockBottomConstraint?.isActive = false
    dockBottomConstraint = dock.bottomAnchor.constraint(equalTo: bottomAnchor)
    dockBottomConstraint?.isActive = true
  }

  /// The height of what the dock shows (toast, hint, mini player); 0 when it shows nothing.
  var dockHeight: CGFloat {
    dock.superview == nil ? 0 : dock.bounds.height
  }

  // MARK: - Keeping

  /// Called before an auto-detected song is added, so the field never flashes "Kept".
  func willAutoAdd(_ item: PlaylistInfo) {
    failedItemIDs.remove(item.tagId)
    keepingItems[item.tagId] = item
    musicButton.keepingProgress = 0
  }

  /// Called once the add finished. A refused or duplicate add isn't being kept.
  func didAutoAdd(_ item: PlaylistInfo, added: Bool) {
    if !added {
      keepingItems[item.tagId] = nil
      updateMusicButtonKeeping(nil)
    }
  }

  /// The Music button's ring: `progress` for the song being kept, gone when nothing is.
  private func updateMusicButtonKeeping(_ progress: Double?) {
    musicButton.keepingProgress =
      keepingItems.isEmpty ? nil : (progress ?? musicButton.keepingProgress)
  }

  /// Called when the free songs are used up and a played song wasn't kept. The unlock sheet
  /// (first time, then at most once a day) or else the toast (once a session) says so.
  func didRefuseForLimit(songTitle: String, presentedUnlock: Bool) {
    guard !presentedUnlock, !didShowLimitToastThisSession, !isMusicShowing else { return }
    didShowLimitToastThisSession = true
    dock.toast.show(.limit(songTitle: FairTitle.split(songTitle).title))
  }

  /// Called when a page's media played but no item was kept (DESIGN 4.2, UX r2 #1). The fallback
  /// is only for audible media the user started that played 10 s, and only once per page; a
  /// protected stream is said once per site per session.
  func pageMediaNotKept(
    tab: some TabState,
    isProtected: Bool,
    isUserStarted: Bool,
    isAudible: Bool,
    playedSeconds: TimeInterval
  ) {
    let itemState: PlaylistItemAddedState = tab.playlistItemState ?? .none
    guard isUserStarted, isAudible, playedSeconds >= 10, itemState == .none,
      let pageURL = tab.visibleURL?.absoluteString
    else { return }
    let reason: FairNotKeptReason = isProtected ? .protected : .unsure
    notKept = (pageURL, reason)
    if isProtected {
      // No rating ask in a session where a protected stream wasn't kept (DESIGN 4.8).
      FairReviewPrompt.noteKeepProblem()
    }
    browser?.refreshFairURLBarStatus()

    guard !isMusicShowing, !notKeptToastPages.contains(pageURL) else { return }
    notKeptToastPages.insert(pageURL)
    let pageTitle = tab.title ?? tab.visibleURL?.host() ?? ""
    if isProtected {
      let site = tab.visibleURL?.baseDomain ?? pageURL
      guard !protectedToastSites.contains(site) else { return }
      protectedToastSites.insert(site)
      dock.toast.show(.protected(pageTitle: pageTitle))
    } else {
      dock.toast.show(.notKept(pageTitle: pageTitle))
    }
  }

  private func downloadProgressUpdated(id: String, percentComplete: Double) {
    guard keepingItems[id] != nil else { return }
    dock.toast.updateProgress(percentComplete / 100, for: id)
    updateMusicButtonKeeping(percentComplete / 100)
  }

  private func downloadStateChanged(
    id: String,
    state: PlaylistDownloadManager.CacheState,
    error: (any Error)?
  ) {
    guard let item = keepingItems[id] else { return }
    switch state {
    case .inProgress:
      return
    case .cached:
      keepingItems[id] = nil
      updateMusicButtonKeeping(nil)
      musicButton.refreshLabel()
      // The first kept song ends the search hint for good.
      isSearchHintPending = false
      updateSearchHint()
      if !isMusicShowing {
        // Teach the first save once. Subsequent saves must not move the
        // page's controls or take a tap meant for the next song.
        pendingKeptBadges += 1
        if FairSaveCount.shared.count == 1 {
          dock.toast.show(.kept(item))
        } else {
          if case .keeping(let shown, _) = dock.toast.model.kind, shown.tagId == id {
            dock.toast.hide()
          }
          flushKeptBadges()
        }
      }
    case .invalid:
      keepingItems[id] = nil
      updateMusicButtonKeeping(nil)
      // A cancelled copy (the song was deleted) has no error and says nothing.
      if error != nil {
        failedItemIDs.insert(id)
        // No rating ask in a session with a failed keep (DESIGN 4.8).
        FairReviewPrompt.noteKeepProblem()
        if !isMusicShowing {
          dock.toast.show(.failed(item))
        }
      } else if case .keeping(let shown, _) = dock.toast.model.kind, shown.tagId == id {
        dock.toast.hide()
      }
    }
    browser?.refreshFairURLBarStatus()
  }

  private func toastAction(_ action: FairKeptToastKind.Action, kind: FairKeptToastKind) {
    switch action {
    case .unlock:
      dock.toast.hide()
      browser?.presentFairUnlock()
    case .retry:
      guard let item = kind.item else { return }
      retry(item)
    }
  }

  private func retry(_ item: PlaylistInfo) {
    failedItemIDs.remove(item.tagId)
    keepingItems[item.tagId] = item
    // The saved item may hold a newer stream than the toast's copy.
    let saved = PlaylistItem.getItem(uuid: item.tagId).map(PlaylistInfo.init(item:)) ?? item
    browser?.startKeepingCopy(of: saved)
    dock.toast.show(.keeping(item, progress: nil))
    browser?.refreshFairURLBarStatus()
  }

  /// The copy of a song added from a page couldn't start: its stream couldn't be found on its
  /// page (or offline copies are switched off). It isn't kept, and the field and the Music
  /// button stop saying "Keeping".
  func keepDidNotStart(_ item: PlaylistInfo) {
    guard keepingItems[item.tagId] != nil else { return }
    downloadStateChanged(id: item.tagId, state: .invalid, error: KeepError.noStream)
  }

  private enum KeepError: Error {
    case noStream
  }

  // MARK: - Address field

  /// The address field's status for the page's song. It shows on every page, not only Brave's
  /// list of video sites, and clears when the tab leaves the page.
  func urlBarState(
    for state: PlaylistItemAddedState,
    item: PlaylistInfo?,
    pageURL: URL?
  ) -> PlaylistURLBarButton.State {
    if let notKept, notKept.pageURL != pageURL?.absoluteString {
      self.notKept = nil
    }
    switch state {
    case .existingItem:
      if let item, failedItemIDs.contains(item.tagId) { return .notKept(.failed) }
      if let item, keepingItems[item.tagId] != nil { return .keeping(item) }
      return .addedToPlaylist(item)
    case .newItem:
      // With auto-add on, a detected song is only left unsaved when the free songs are used up.
      if !FairUnlock.shared.isUnlocked, FairSaveCount.shared.count >= FairSaveCount.shared.limit {
        return .notKept(.limit)
      }
      return .addToPlaylist
    case .none:
      if let notKept { return .notKept(notKept.reason) }
      return .none
    }
  }

  /// Kept and Keeping open Music on the song; Not kept explains why in the toast. Returns whether
  /// the tap was handled.
  func handleURLBarTap(tab: some TabState, state: PlaylistURLBarButton.State) -> Bool {
    switch state {
    case .addedToPlaylist(let item), .keeping(let item):
      openMusic(item)
      return true
    case .notKept(let reason):
      let pageTitle = tab.title ?? tab.visibleURL?.host() ?? ""
      switch reason {
      case .limit:
        browser?.presentFairUnlock()
      case .protected:
        dock.toast.show(.protected(pageTitle: pageTitle))
      case .unsure:
        dock.toast.show(.notKept(pageTitle: pageTitle))
      case .failed:
        if let item = tab.playlistItem {
          dock.toast.show(.failed(item))
        }
      }
      return true
    case .addToPlaylist, .none:
      return false
    }
  }

  // MARK: - Search hint

  /// After a search from a tile or the field, until the first song is kept (DESIGN 4.1b).
  func searchSubmitted() {
    guard !isSearchHintDismissed, FairSaveCount.shared.count == 0 else { return }
    isSearchHintPending = true
    updateSearchHint()
  }

  /// Re-evaluated when the page changes: Home has its own guidance, so the hint hides there.
  func pageDidChange() {
    updateSearchHint()
  }

  private func updateSearchHint() {
    guard let browser else { return }
    let isHome = browser.tabManager.selectedTab?.visibleURL?.isNewTabURL ?? true
    let shows = isSearchHintPending && FairSaveCount.shared.count == 0 && !isHome
    // At AX3 and above the strip would stack too high with the field and the switch, so the
    // field carries the hint in place of the host (UX r2 #7).
    let isLargeText =
      browser.traitCollection.preferredContentSizeCategory >= .accessibilityExtraLarge
    dock.searchHint.isHidden = !shows || isLargeText
    browser.topToolbar.locationView.fairHintText =
      shows && isLargeText ? Strings.FairBrowse.homeHint : nil
  }

  // MARK: - Music

  /// Hosts Music's mini player above the address field while the library plays (DESIGN 3.2,
  /// map 6c). The shared player model exists once Music has been opened; it draws nothing until
  /// the library has played this session.
  func refreshMiniPlayer() {
    // Fair Music Browser v2: hidden while a page has the audio (DESIGN 3.2).
    defer { dock.miniPlayerSlot.isHidden = miniPlayerHost == nil || isMiniPlayerYieldedToPage }
    guard let browser else { return }
    let model = PlaylistCoordinator.shared.playerModel
    guard model !== miniPlayerModel || (model != nil) != (miniPlayerHost != nil) else { return }
    if let miniPlayerHost {
      miniPlayerHost.willMove(toParent: nil)
      miniPlayerHost.view.removeFromSuperview()
      miniPlayerHost.removeFromParent()
      self.miniPlayerHost = nil
    }
    miniPlayerModel = model
    musicButton.playerModel = model
    guard let model else { return }
    let host = UIHostingController(
      rootView: FairMiniPlayer(playerModel: model, inBrowse: true) { [weak self] in
        FairMusicLaunch.opensNowPlaying = true
        self?.openMusic(nil)
      }
    )
    host.sizingOptions = [.intrinsicContentSize]
    host.view.backgroundColor = .clear
    host.view.translatesAutoresizingMaskIntoConstraints = false
    browser.addChild(host)
    dock.miniPlayerSlot.addSubview(host.view)
    NSLayoutConstraint.activate([
      host.view.leadingAnchor.constraint(equalTo: dock.miniPlayerSlot.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: dock.miniPlayerSlot.trailingAnchor),
      host.view.topAnchor.constraint(equalTo: dock.miniPlayerSlot.topAnchor),
      host.view.bottomAnchor.constraint(equalTo: dock.miniPlayerSlot.bottomAnchor),
    ])
    host.didMove(toParent: browser)
    miniPlayerHost = host
  }

  /// One audio source at a time (DESIGN 3.2): a page that starts playing pauses the library and
  /// hides the mini player. The library never resumes by itself; the mini player returns when
  /// Music is next opened and closed.
  func pageMediaDidStartPlaying() {
    PlaylistCoordinator.shared.playerModel?.yieldToPage()
    guard !isMiniPlayerYieldedToPage else { return }
    isMiniPlayerYieldedToPage = true
    refreshMiniPlayer()
  }

  /// The one rating ask (DESIGN 4.8): between songs, when a page's kept song ends.
  func pageSongEnded() {
    FairReviewPrompt.askAfterPageSongEnded(
      keptSongs: FairSaveCount.shared.count,
      isSheetPresented: browser?.presentedViewController != nil
    )
  }

  /// One audio source at a time (DESIGN 3.2): starting the library pauses the page.
  private func openMusic(_ item: PlaylistInfo?) {
    browser?.tabManager.selectedTab?.pauseAllMediaPlayback()
    browser?.openFairMusic(item)
  }

  /// Opening Music answers "was it kept?": the toast goes and the badge clears.
  func musicWillOpen() {
    // Music pauses the page (`PlaylistCoordinator.getPlaylistController`), so the library may
    // take the audio back and the mini player can return when Music closes (DESIGN 3.2).
    isMiniPlayerYieldedToPage = false
    pendingKeptBadges = 0
    UserDefaults.standard.set(0, forKey: FairModeStrings.unseenKeptCountKey)
    dock.toast.hide(animated: false)
  }

  private var isMusicShowing: Bool {
    browser?.presentedViewController is PlaylistHostingController
  }

  private func flushKeptBadges() {
    guard pendingKeptBadges > 0 else { return }
    defer { pendingKeptBadges = 0 }
    guard !isMusicShowing else { return }
    let defaults = UserDefaults.standard
    let unseen = defaults.integer(forKey: FairModeStrings.unseenKeptCountKey)
    defaults.set(unseen + pendingKeptBadges, forKey: FairModeStrings.unseenKeptCountKey)
  }
}

/// Fair Music Browser v2: the stack directly above the address field: the kept toast, the search
/// hint, then the mini player while the library plays (DESIGN 3.2). Touches outside its views
/// reach the page.
final class FairBrowseDock: UIView {
  let toast = FairKeptToastView()
  let searchHint = FairSearchHint()
  /// Hosts Music's shared mini player in Browse (map row 6c); see `refreshMiniPlayer()`.
  let miniPlayerSlot = UIView()
  var onContentSizeChange: (() -> Void)?
  /// Called when the dock's height changes (a toast, the hint or the mini player shows or hides).
  var onHeightChange: (() -> Void)?
  private var lastLayoutHeight: CGFloat = 0

  override init(frame: CGRect) {
    super.init(frame: frame)
    searchHint.isHidden = true
    miniPlayerSlot.isHidden = true
    let stack = UIStackView(arrangedSubviews: [toast, searchHint, miniPlayerSlot])
    stack.axis = .vertical
    stack.alignment = .fill
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
      (self: FairBrowseDock, _: UITraitCollection) in
      self.onContentSizeChange?()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  override func layoutSubviews() {
    super.layoutSubviews()
    if bounds.height != lastLayoutHeight {
      lastLayoutHeight = bounds.height
      onHeightChange?()
    }
  }

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let view = super.hitTest(point, with: event)
    return view === self || view is UIStackView ? nil : view
  }
}
