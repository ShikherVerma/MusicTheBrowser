// Copyright 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/.

import AVKit
import BraveCore
import BraveShared
import BraveStrings
import Combine
import Data
import DesignSystem
import Foundation
import MediaPlayer
import OrderedCollections
import Playlist
import Preferences
import Strings
import SwiftUI
import os

public final class PlayerModel: ObservableObject {

  public init(
    mediaStreamer: PlaylistMediaStreamer?,
    initialPlaybackInfo: InitialPlaybackInfo?
  ) {
    self.mediaStreamer = mediaStreamer
    self.initialPlaybackInfo = initialPlaybackInfo

    player.seek(to: .zero)
    player.actionAtItemEnd = .none

    playerLayer.videoGravity = .resizeAspect
    playerLayer.needsDisplayOnBoundsChange = true
    playerLayer.player = player

    // Music Browser: audio only. No picture-in-picture controller at all, so
    // no automatic PiP on background and no PiP button in the player.
    pipController = nil
    pipController?.delegate = pictureInPictureDelegate

    setupPlayerKeyPathObservation()
    setupPlayerNotifications()
    setupLastSongRemembering()
    setupPictureInPictureKeyPathObservation()
    setupPlaylistManagerObservation()

    Task { @MainActor in
      await updateSystemPlayer()
    }

    // FIXME: Maybe only set this before first playback
    DispatchQueue.global().async {
      // should mode be `.moviePlayback`?
      try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
      try? AVAudioSession.sharedInstance().setActive(true)
    }
  }

  deinit {
    if isPlaying {
      log.warning("PlayerModel deallocated without first stopping the underlying media.")
      player.replaceCurrentItem(with: nil)
    }
    DispatchQueue.global().async {
      try? AVAudioSession.sharedInstance().setActive(false)
    }
    if ownsNowPlaying {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      Task { @MainActor in
        UIApplication.shared.endReceivingRemoteControlEvents()
      }
    }
  }

  private let log = Logger(subsystem: Bundle.main.bundleIdentifier!, category: "PlayerModel")

  // MARK: - Player Status

  // Fair Music Browser v3: public so Browse's Music button turns while Music plays.
  public internal(set) var isPlaying: Bool {
    get {
      player.timeControlStatus == .playing
    }
    set {
      if newValue {
        play()
      } else {
        pause()
      }
    }
  }

  var currentTime: TimeInterval {
    guard let item = player.currentItem else { return 0 }
    switch duration {
    case .seconds(let timeInterval):
      return max(0, min(timeInterval, item.currentTime().seconds))
    case .unknown, .indefinite:
      let currentTime = item.currentTime()
      if currentTime.isIndefinite || currentTime.seconds.isNaN {
        return 0
      }
      return currentTime.seconds
    }
  }

  enum ItemDuration {
    case unknown
    case seconds(TimeInterval)
    case indefinite  // Live video

    var seconds: TimeInterval? {
      if case .seconds(let timeInterval) = self {
        return timeInterval
      }
      return nil
    }

    var isIndefinite: Bool {
      if case .indefinite = self {
        return true
      }
      return false
    }

    init(_ seconds: TimeInterval) {
      if !seconds.isFinite || seconds == .greatestFiniteMagnitude {
        self = .indefinite
      } else {
        self = .seconds(seconds)
      }
    }
  }

  @Published private(set) var duration: ItemDuration = .unknown

  var currentTimeStream: AsyncStream<TimeInterval> {
    return .init { [weak self] continuation in
      guard let self else { return }
      let observer = player.addCancellablePeriodicTimeObserver(forInterval: 500) { [weak self] _ in
        guard let self else { return }
        continuation.yield(currentTime)
      }
      // Should be tied to the View, but adding one extra killswitch
      self.cancellables.insert(observer)
      continuation.onTermination = { _ in
        observer.cancel()
      }
    }
  }

  // MARK: - Player Controls

  // The web player and the library share Control Center. A paused library must not
  // publish delayed KVO/artwork updates or consume commands meant for the page.
  private var ownsNowPlaying = false
  private var remoteTargets: Set<AnyCancellable> = []
  private var resumeAfterInterruption = false
  @MainActor private var preparationID = UUID()

  @MainActor public func yieldToPage() {
    preparationID = UUID()
    isLoadingStreamingURL = false
    resumeAfterInterruption = false
    player.pause()  // Also cancels an AVPlayer waiting to buffer.
    guard ownsNowPlaying else { return }
    ownsNowPlaying = false
    systemPlayerArtworkFetchTask?.cancel()
    remoteTargets.removeAll()
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    lockScreenPosition = nil
    UIApplication.shared.endReceivingRemoteControlEvents()
  }

  func play() {
    if isPlaying {
      return
    }
    // Recover from an empty player when a selection still exists.
    // This happens when a previous prepare left `currentItem == nil` (e.g. cache was missing and resolution failed)
    // and the user has since made the asset available by tapping "Save offline data".
    if player.currentItem == nil {
      Task { @MainActor in
        guard selectedItemID != nil, !isLoadingStreamingURL else { return }
        await prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
      }
      return
    }
    if isStreaming {
      Task { @MainActor in
        let request = preparationID
        if await !playOnFromSavedCopy(), request == preparationID { startPlaying() }
      }
      return
    }
    startPlaying()
  }

  /// Plays the player's current item.
  private func startPlaying() {
    if case .seconds(let duration) = duration, currentTime == duration {
      player.seek(to: .zero)
    }
    if let uuid = selectedItemUUID {
      PlaylistItem.updateLastPlayedDate(uuid: uuid, date: .now)
    }
    // Fair Music Browser: one audio source at a time; the library starting pauses the page.
    FairNowPlaying.libraryWillPlay()
    if !ownsNowPlaying {
      ownsNowPlaying = true
      setupRemoteCommandCenterHandlers()
      Task { @MainActor [weak self] in
        guard let self, ownsNowPlaying else { return }
        UIApplication.shared.beginReceivingRemoteControlEvents()
        await updateSystemPlayer(loadArtwork: true)
      }
    }
    player.play()
  }

  public func pause() {
    if !isPlaying {
      return
    }
    player.pause()
  }

  public func stop() {
    if !isPlaying {
      return
    }
    player.pause()
    Task {
      await updateCurrentItem(nil)
    }
  }

  let seekInterval: TimeInterval = 15.0

  func seekBackwards() async {
    guard let currentItem = player.currentItem, currentItem.status == .readyToPlay else {
      return
    }
    await seek(to: currentItem.currentTime().seconds - seekInterval)
  }

  func seekForwards() async {
    guard let currentItem = player.currentItem, currentItem.status == .readyToPlay else {
      return
    }
    await seek(to: currentItem.currentTime().seconds + seekInterval)
  }

  func seek(to time: TimeInterval, accurately: Bool = false) async {
    let seekTime = CMTime(seconds: time, preferredTimescale: 1000)
    await player.seek(
      to: seekTime,
      toleranceBefore: accurately ? .zero : .positiveInfinity,
      toleranceAfter: accurately ? .zero : .positiveInfinity
    )
    await updateSystemPlayer()
  }

  private func handleAudioInterruption(
    type: AVAudioSession.InterruptionType,
    options: AVAudioSession.InterruptionOptions?
  ) {
    switch type {
    case .began:
      resumeAfterInterruption = ownsNowPlaying && player.rate > 0
      pause()
    case .ended:
      defer { resumeAfterInterruption = false }
      if resumeAfterInterruption, let options, options.contains(.shouldResume) {
        play()
      }
    @unknown default:
      break
    }
  }

  // MARK: - Playback Extras

  public enum RepeatMode: Int, Hashable {
    case none
    case one
    case all

    mutating func cycle() {
      switch self {
      case .none: self = .one
      case .one: self = .all
      case .all: self = .none
      }
    }
  }

  @MainActor @Published var repeatMode: RepeatMode =
    .init(rawValue: Preferences.Playlist.repeatMode.value) ?? .none
  {
    didSet {
      Task { await updateSystemPlayer() }
      Preferences.Playlist.repeatMode.value = repeatMode.rawValue
    }
  }

  @MainActor @Published var isShuffleEnabled: Bool = Preferences.Playlist.isShuffleEnabled.value {
    didSet {
      if oldValue != isShuffleEnabled {
        makeItemQueue(selectedItemID: selectedItemID)
        Task { await updateSystemPlayer() }
        Preferences.Playlist.isShuffleEnabled.value = isShuffleEnabled
      }
    }
  }

  struct PlaybackSpeed: Hashable, Identifiable {
    var rate: Float
    var braveSystemName: String

    var id: Float {
      rate
    }

    static let normal = Self(rate: 1.0, braveSystemName: "leo.1x")
    static let audio = Self(rate: 1.2, braveSystemName: "leo.1.2x")
    static let fast = Self(rate: 1.5, braveSystemName: "leo.1.5x")
    static let faster = Self(rate: 2.0, braveSystemName: "leo.2x")

    static let supportedSpeeds: [Self] = [.normal, .audio, .fast, .faster]

    mutating func cycle() {
      switch self {
      case .normal: self = .audio
      case .audio: self = .fast
      case .fast: self = .faster
      case .faster: self = .normal
      default: self = .fast
      }
    }
  }

  @MainActor @Published var playbackSpeed: PlaybackSpeed = .normal {
    didSet {
      player.defaultRate = playbackSpeed.rate
      if isPlaying {
        player.rate = playbackSpeed.rate
      }
      Task { await updateSystemPlayer() }
    }
  }

  private var sleepTimer: Task<Void, Never>?
  enum SleepTimerCondition {
    case date(Date)
    case itemPlaybackCompletion
  }
  @MainActor @Published var sleepTimerCondition: SleepTimerCondition? {
    didSet {
      sleepTimer?.cancel()
      guard let sleepTimerCondition else {
        return
      }
      if case .date(let date) = sleepTimerCondition {
        sleepTimer = Task { @MainActor [weak self] in
          try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
          guard !Task.isCancelled else { return }
          self?.pause()
          self?.sleepTimerCondition = nil
        }
      }
    }
  }

  // MARK: - UI

  /// Whether or not the video that is currently loaded into the `AVPlayer` is a potrait video
  var isPortraitVideo: Bool {
    guard let item = player.currentItem else { return false }
    return item.presentationSize.height > item.presentationSize.width
  }

  /// The aspect ratio of the current video
  var aspectRatio: Double {
    guard let item = player.currentItem else { return 16 / 9 }
    return item.presentationSize.width / item.presentationSize.height
  }

  @MainActor @Published public var isPlayerInForeground: Bool = true

  // MARK: - Picture in Picture

  private var pipController: AVPictureInPictureController?
  public weak var pictureInPictureDelegate: AVPictureInPictureControllerDelegate? {
    didSet {
      pipController?.delegate = pictureInPictureDelegate
    }
  }

  var isPictureInPictureSupported: Bool {
    AVPictureInPictureController.isPictureInPictureSupported()
      && pipController?.isPictureInPicturePossible == true
  }

  public var isPictureInPictureActive: Bool {
    pipController?.isPictureInPictureActive ?? false
  }

  public func startPictureInPicture() {
    pipController?.startPictureInPicture()
  }

  public func stopPictureInPicture() {
    pipController?.stopPictureInPicture()
  }

  private func setupPictureInPictureKeyPathObservation() {
    guard let pipController else { return }
    func subscriber<Value>(
      for keyPath: KeyPath<AVPictureInPictureController, Value>
    ) -> AnyCancellable {
      objectWillChangeSubscriber(on: pipController, for: keyPath)
    }
    cancellables.formUnion([
      subscriber(for: \.isPictureInPicturePossible),
      subscriber(for: \.isPictureInPictureActive),
    ])
  }

  // MARK: - AirPlay

  var allowsExternalPlayback: Bool {
    player.allowsExternalPlayback
  }

  // MARK: - Playlist Queue

  public struct InitialPlaybackInfo {
    public var itemUUID: String
    public var timestamp: TimeInterval

    public init(itemUUID: String, timestamp: TimeInterval) {
      self.itemUUID = itemUUID
      self.timestamp = timestamp
    }
  }

  public let mediaStreamer: PlaylistMediaStreamer?
  public let initialPlaybackInfo: InitialPlaybackInfo?

  private(set) var selectedItemUUID: String?

  @MainActor @Published var selectedItemID: PlaylistItem.ID? {
    willSet {
      if selectedItem != nil {
        let currentTime = currentTime
        let duration = duration.seconds ?? 0
        // Reset the current item's last played time if you changed videos in the last 10s
        persistPlaybackTimeForSelectedItem(
          (duration - 10...duration).contains(currentTime) ? 0 : currentTime
        )
      }
    }
    didSet {
      selectedItemUUID = selectedItemID.flatMap { PlaylistItem.getItem(id: $0)?.uuid }
      Task { await updateSystemPlayer(loadArtwork: true) }
    }
  }

  @MainActor @Published var selectedFolderID: PlaylistFolder.ID = PlaylistFolder.savedFolderUUID
  @MainActor @Published var isLoadingStreamingURL: Bool = false
  /// Fair Music Browser: the selected song is the one that was open when the app last closed,
  /// paused where it was (`prepareItemQueue`).
  @MainActor @Published private(set) var fairRestoredLastSong = false

  var itemQueue: OrderedSet<PlaylistItem.ID> = []
  var seekToInitialTimestamp: TimeInterval?

  @MainActor private var selectedFolder: PlaylistFolder? {
    PlaylistFolder.getFolder(uuid: selectedFolderID)
  }

  @MainActor private var selectedItem: PlaylistItem? {
    selectedItemID.flatMap { PlaylistItem.getItem(id: $0) }
  }

  public var currentlyPlayingItemUUID: String? {
    selectedItemUUID
  }

  @MainActor public func prepareItemQueue() async {
    let firstLoadAutoPlay = Preferences.Playlist.firstLoadAutoPlay.value
    let lastPlayedItemURL = Preferences.Playlist.lastPlayedItemUrl.value

    if !itemQueue.isEmpty {
      // Already prepared the queue, no need to do so again
      return
    }

    // Make an initial queue without any selected item
    makeItemQueue(selectedItemID: nil)
    // Possibly update the selected folder based on the last item played
    let lastPlayedItem: PlaylistItem? =
      lastPlayedItemURL
      .map { PlaylistItem.getItems(pageSrc: $0) }?.first
    if let initialPlaybackInfo,
      let item = PlaylistItem.getItem(uuid: initialPlaybackInfo.itemUUID)
    {
      // If we're coming from a tab with some initial video data update the folder & item
      seekToInitialTimestamp = initialPlaybackInfo.timestamp
      selectedItemID = item.id
      if let folderID = selectedItem?.playlistFolder?.id {
        selectedFolderID = folderID
      }
      // Remake the item queue with the newly selected item
      makeItemQueue(selectedItemID: selectedItemID)
    } else {
      // Just opening playlist without inherited item data, so restore the previously watched item
      // or just auto-play the first item if the pref is on
      if let lastPlayedItem {
        if let lastPlayedItemParentFolder = lastPlayedItem.playlistFolder {
          selectedFolderID = lastPlayedItemParentFolder.id
        }
        selectedItemID = lastPlayedItem.id
        // Fair Music Browser: the song that was playing when the app closed is the only one that
        // continues where it was (`FairPlaybackStart`). Music shows it paused there, in the queue
        // it played from.
        seekToInitialTimestamp = FairPlaybackStart.relaunchOffset(lastPlayedItem.lastPlayedOffset)
        fairRestoredLastSong = true
        restoreLastQueue(containing: lastPlayedItem)
        // Remake the item queue with the newly selected item
        makeItemQueue(selectedItemID: selectedItemID)
      } else {
        selectedItemID = itemQueue.first
      }
    }

    if !isPlaying {
      await self.prepareToPlaySelectedItem(
        initialOffset: seekToInitialTimestamp,
        playImmediately: initialPlaybackInfo != nil || firstLoadAutoPlay
      )
    }
    seekToInitialTimestamp = nil
  }

  /// Fair Music Browser v3: a mix or the "Kept lately" shelf plays its own songs in this order
  /// instead of the folder's. `nil` plays the selected folder.
  @MainActor private(set) var customQueue: (title: String, items: [PlaylistItem.ID])?
  /// Fair Music Browser v3: what Now Playing says it is "Playing from" when it isn't a folder.
  @MainActor @Published private(set) var customQueueTitle: String?

  /// Fair Music Browser v3: plays `items` as their own queue, from `start` (or else the first
  /// song, or a random one when shuffling).
  @MainActor func playQueue(
    _ items: [PlaylistItem.ID],
    startingAt start: PlaylistItem.ID? = nil,
    title: String,
    shuffle: Bool
  ) async {
    guard !items.isEmpty else { return }
    customQueue = (title, items)
    customQueueTitle = title
    Preferences.Playlist.fairLastQueueTitle.value = title
    Preferences.Playlist.fairLastQueueItems.value = items.compactMap {
      PlaylistItem.getItem(id: $0)?.uuid
    }
    if isShuffleEnabled != shuffle {
      isShuffleEnabled = shuffle
    }
    let first = start ?? (shuffle ? items.randomElement() : items.first)
    makeItemQueue(selectedItemID: first)
    selectedItemID = first
    await prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
  }

  /// Fair Music Browser v3: back to the folder's queue (a song picked from a list).
  @MainActor func useFolderQueue() {
    customQueue = nil
    customQueueTitle = nil
    Preferences.Playlist.fairLastQueueTitle.value = nil
    Preferences.Playlist.fairLastQueueItems.value = []
  }

  /// Fair Music Browser: after a relaunch, the queue the last song played from (`playQueue`), if
  /// that song is in it; otherwise its folder plays.
  @MainActor private func restoreLastQueue(containing item: PlaylistItem) {
    guard let title = Preferences.Playlist.fairLastQueueTitle.value, let uuid = item.uuid,
      Preferences.Playlist.fairLastQueueItems.value.contains(uuid)
    else { return }
    let items = Preferences.Playlist.fairLastQueueItems.value.compactMap {
      PlaylistItem.getItem(uuid: $0)?.id
    }
    customQueue = (title, items)
    customQueueTitle = title
  }

  @MainActor func makeItemQueue(selectedItemID: PlaylistItem.ID?) {
    let folder =
      selectedItemID.flatMap {
        PlaylistItem.getItem(id: $0)?.playlistFolder
      } ?? selectedFolder
    var queue: OrderedSet<PlaylistItem.ID> = []
    var items =
      customQueue?.items.filter { PlaylistItem.getItem(id: $0) != nil }
      ?? PlaylistItem.getItems(parentFolder: folder).map(\.id)
    if isShuffleEnabled {
      if let selectedItemID {
        items.removeAll(where: { $0 == selectedItemID })
        queue.append(selectedItemID)
      }
      queue.append(contentsOf: items.shuffled())
    } else {
      queue = OrderedSet(items)
    }
    itemQueue = queue
  }

  @MainActor func playPreviousItem() async {
    guard let currentItem = selectedItem,
      let currentItemIndex = itemQueue.firstIndex(of: currentItem.id)
    else {
      return
    }

    // Fair Music Browser: a few seconds in, Previous goes back to this song's start; on the first
    // song in the queue it always does.
    switch FairPlaybackStart.previousAction(
      currentTime: currentTime,
      isFirstInQueue: currentItem.id == itemQueue.first
    ) {
    case .restartCurrent:
      await seek(to: 0)
    case .previousItem:
      selectedItemID = itemQueue[currentItemIndex - 1]
      await self.prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
    }
  }

  /// Whether or not calling `playNextItem` will result in playing anything
  @MainActor var canPlayNextItem: Bool {
    nextItemID != nil
  }

  @MainActor private var nextItemID: PlaylistItem.ID? {
    guard let selectedItemID, let currentItemIndex = itemQueue.firstIndex(of: selectedItemID) else {
      return nil
    }
    if repeatMode == .one {
      // Replay the current video regardless of shuffle state/queue
      return selectedItemID
    }
    if selectedItemID == itemQueue.last {
      if repeatMode == .all {
        // Last item in the set and repeat mode is on, start from the beginning of the queue
        return itemQueue.first
      }
      // Nothing to play if not repeating
      return nil
    }
    // This should be safe as we've already checked if the selected item is the last in the queue
    return itemQueue[currentItemIndex + 1]
  }

  @MainActor func playNextItem() async {
    pause()

    let nextItemID = self.nextItemID
    if selectedItemID != nil, nextItemID == selectedItemID {
      // Re-playing the same item again due to repeat mode
      play()
      return
    }

    if nextItemID != nil || player.currentItem == nil {
      // We'll set the selected item to the next item, or nil it out completely if we were never
      // able to set the player item at all due to an error meaning controls wouldn't work anyways
      self.selectedItemID = nextItemID
      await prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
    }
  }

  /// Fair Music Browser: songs skipped in a row because they couldn't play.
  @MainActor private var consecutiveUnplayableSkips = 0

  /// Fair Music Browser: a song that can't play now (no copy on the phone and its stream can't
  /// be found, or offline) is skipped, as a music app skips an unavailable song; its row and
  /// Now Playing say "Not kept · Try again". After a whole queue of such songs playback stops.
  @MainActor private func skipUnplayableItem() async {
    consecutiveUnplayableSkips += 1
    guard consecutiveUnplayableSkips < max(itemQueue.count, 1) else {
      consecutiveUnplayableSkips = 0
      return
    }
    await playNextItem()
  }

  @MainActor func prepareToPlaySelectedItem(
    initialOffset: TimeInterval?,
    playImmediately: Bool
  ) async {
    guard let item = selectedItem else { return }
    let request = UUID()
    preparationID = request
    isLoadingStreamingURL = false
    duration = .unknown
    var playerItemToReplace: AVPlayerItem?
    if let cachedData = item.cachedData {
      if let cachedDataURL = await PlaylistItem.resolvingCachedData(cachedData) {
        playerItemToReplace = await Task.detached {
          .init(asset: AVURLAsset(url: cachedDataURL))
        }.value
      }
    }
    guard request == preparationID, item.id == selectedItemID else { return }
    if playerItemToReplace == nil,
      Reachability.shared.status.connectionType == .offline
    {
      // Completely offline with no local cache to fall back on: skip it instead of waiting on a
      // doomed stream resolution.
      if playImmediately {
        await skipUnplayableItem()
      }
      return
    }
    if playerItemToReplace == nil, let mediaStreamer {
      if !isPictureInPictureActive {
        // Stop the current video and start loading the streaming video, but only if we're not
        // in pip, since setting the item to nil during pip will cause it to close.
        await updateCurrentItem(nil)
      }
      guard request == preparationID else { return }
      isLoadingStreamingURL = true
      do {
        let newItem = try await mediaStreamer.loadMediaStreamingAsset(.init(item: item))
        if let url = URL(string: newItem.src) {
          playerItemToReplace = await Task.detached {
            .init(asset: AVURLAsset(url: url))
          }.value
        }
      } catch {
        guard request == preparationID else { return }
        isLoadingStreamingURL = false
        if playImmediately {
          await skipUnplayableItem()
        }
        return
      }
      guard request == preparationID else { return }
      isLoadingStreamingURL = false
    }
    if let playerItem = playerItemToReplace {
      consecutiveUnplayableSkips = 0
      if let (_, _, duration) = try? await playerItem.asset.load(.isPlayable, .tracks, .duration) {
        guard request == preparationID else { return }
        self.duration = itemDurationForAssetDuration(duration)
        // Update the PlaylistItem's duration if its missing
        if item.duration.isZero, case .seconds(let timeInterval) = self.duration, timeInterval > 0 {
          item.duration = timeInterval
          PlaylistItem.updateItem(.init(item: item))
        }
      }
      guard request == preparationID, item.id == selectedItemID else { return }
      if playImmediately {
        pause()
      }
      playerItemID = item.id
      await updateCurrentItem(playerItem)
      guard request == preparationID else { return }
      // Fair Music Browser: a song starts at 0:00 unless the caller resumes it (the song open
      // when the app closed, a page handing over, a mid-song cache refresh). Brave's "resume
      // where left off" and the saved offsets of other songs don't apply.
      if let initialOffset {
        await seek(to: initialOffset, accurately: true)
      }
      if playImmediately, request == preparationID {
        startPlaying()
      }
    }
  }

  /// Fair Music Browser: the player's current item comes from the web, not from the song's copy.
  private var isStreaming: Bool {
    guard let asset = player.currentItem?.asset as? AVURLAsset else { return false }
    return !asset.url.isFileURL
  }

  /// Fair Music Browser: a song opened while it was still being kept plays from the web, and a
  /// stream can stop for good. Once the song's copy is on the phone, it goes on from the copy,
  /// where it was. Returns false when there is no copy to go on from.
  @MainActor private func playOnFromSavedCopy() async -> Bool {
    let request = preparationID
    guard isStreaming, let item = selectedItem, playerItemID == item.id,
      let cachedData = item.cachedData,
      await PlaylistItem.resolvingCachedData(cachedData) != nil,
      request == preparationID, item.id == selectedItemID
    else { return false }
    await prepareToPlaySelectedItem(
      initialOffset: currentTime > 0 ? currentTime : nil,
      playImmediately: true
    )
    return true
  }

  private func itemDurationForAssetDuration(_ duration: CMTime) -> ItemDuration {
    if !duration.isValid {
      return .unknown
    }
    if duration.isIndefinite {
      return .indefinite
    }
    return .seconds(duration.seconds)
  }

  /// Saved so the song open when the app closes continues there on the next launch: the song
  /// Music shows, not a song only selected because it is first in the library.
  @MainActor func persistPlaybackTimeForSelectedItem(_ time: TimeInterval) {
    guard let selectedItem, fairShowsMiniPlayer else { return }
    PlaylistManager.shared.updateLastPlayed(item: .init(item: selectedItem), playTime: time)
  }

  /// Fair Music Browser: how often the playing song's position is saved.
  static let lastSongSaveInterval: TimeInterval = 5

  /// Fair Music Browser: the last song is saved while it plays (every few seconds, and when it
  /// starts or stops), not only when the app leaves the foreground: a relaunch brings back the
  /// song last heard, where it was, also after the app was closed while it played on in the
  /// background or moved on to its next song there.
  private func setupLastSongRemembering() {
    let observer = player.addCancellablePeriodicTimeObserver(
      forInterval: Self.lastSongSaveInterval * 1000
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, self.player.currentItem != nil, self.playerItemID == self.selectedItemID
        else { return }
        self.persistPlaybackTimeForSelectedItem(self.currentTime)
      }
    }
    cancellables.insert(observer)
  }

  // MARK: -

  private let player: AVPlayer = .init()
  private var currentItem: AVPlayerItem? {
    player.currentItem
  }
  /// Fair Music Browser: the song the player's current item plays. Until a newly selected song's
  /// item replaces it, the player still has the previous song's position and length.
  @MainActor private var playerItemID: PlaylistItem.ID?
  nonisolated private func updateCurrentItem(_ item: AVPlayerItem?) async {
    player.replaceCurrentItem(with: item)
    await MainActor.run {
      setupPlayerItemKeyPathObservation()
    }
    await updateSystemPlayer()
  }
  private(set) var playerLayer: AVPlayerLayer = .init()

  private var cancellables: Set<AnyCancellable> = []
  private var itemCancellables: Set<AnyCancellable> = []

  /// Sets up NotificationCenter notifications
  private func setupPlayerNotifications() {
    let center = NotificationCenter.default
    let didPlayToEndTime = center.addObserver(
      forName: AVPlayerItem.didPlayToEndTimeNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      guard let self, ownsNowPlaying, let ended = notification.object as? AVPlayerItem,
        ended === currentItem else { return }
      MainActor.assumeIsolated {
        if self.selectedItem != nil {
          // Reset the play time of the item that just finished
          self.persistPlaybackTimeForSelectedItem(0)
        }
        if case .itemPlaybackCompletion = self.sleepTimerCondition {
          self.pause()
          self.sleepTimerCondition = nil
        } else {
          Task {
            await self.playNextItem()
          }
        }
      }
    }
    let interruption = center.addObserver(
      forName: AVAudioSession.interruptionNotification,
      object: AVAudioSession.sharedInstance(),
      queue: .main,
      using: { [weak self] notification in
        guard let self,
          let userInfo = notification.userInfo,
          let typeInfo = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: typeInfo)
        else {
          return
        }
        let options = (userInfo[AVAudioSessionInterruptionOptionKey] as? UInt).map(
          AVAudioSession.InterruptionOptions.init(rawValue:)
        )
        handleAudioInterruption(type: type, options: options)
      }
    )

    // In order for AVPlayer to correctly continue playing in the background you need to remove it
    // from any active AVPlayerLayer's
    let didEnterBackground = center.addObserver(
      forName: UIApplication.didEnterBackgroundNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      MainActor.assumeIsolated {
        self.isPlayerInForeground = false
      }
      if isPictureInPictureActive || !isPlaying {
        return
      }
      playerLayer.player = nil
    }

    // Restore the AVPlayer to the AVPlayerLayer if it was previously removed on background
    let willEnterForeground = center.addObserver(
      forName: UIApplication.willEnterForegroundNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      MainActor.assumeIsolated {
        self.isPlayerInForeground = true
      }
      if isPictureInPictureActive || playerLayer.player != nil {
        return
      }
      playerLayer.player = player
    }

    let willResignActive = center.addObserver(
      forName: UIApplication.willResignActiveNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      MainActor.assumeIsolated {
        self.persistPlaybackTimeForSelectedItem(self.currentTime)
      }
    }

    let willTerminate = center.addObserver(
      forName: UIApplication.willTerminateNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      MainActor.assumeIsolated {
        self.persistPlaybackTimeForSelectedItem(self.currentTime)
      }
    }

    cancellables.formUnion([
      .init { _ = didPlayToEndTime },
      .init { _ = interruption },
      .init { _ = didEnterBackground },
      .init { _ = willEnterForeground },
      .init { _ = willResignActive },
      .init { _ = willTerminate },
    ])
  }

  /// Reacts to download lifecycle events from `PlaylistManager` so the player stays consistent with what's actually on disk.
  ///
  /// Specifically, when the user taps "Save offline data" for the currently selected item, the player may already be holding a stale `AVPlayerItem`
  /// from an earlier prepare — typically a streaming URL that was resolved because the item's `cachedData` bookmark survived an
  /// eviction of the actual file. In that state, `play()`'s smart recovery doesn't fire (it only triggers when `currentItem == nil`),
  /// so a tap on play just runs `seek+play` against the stale asset and the user sees nothing happen. Replacing `currentItem`
  /// with one backed by the freshly cached file unblocks the next play tap deterministically.
  ///
  /// Note: The player is not interrupted if it is actively playing a different content
  private func setupPlaylistManagerObservation() {
    PlaylistManager.shared.downloadStateChanged
      .sink { [weak self] event in
        guard let self, event.state == .cached else { return }
        Task { @MainActor in
          // Skip when an initial prepare is still in flight: it would race ours and could
          // overwrite the local `AVPlayerItem` we install with a streaming one once it
          // finishes resolving. The user can tap play once the original prepare settles.
          guard event.id == self.selectedItem?.uuid,
            !self.isPlaying,
            !self.isLoadingStreamingURL
          else { return }
          // Fair Music Browser: a song waiting for its stream was playing, so it plays on.
          if self.player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
            _ = await self.playOnFromSavedCopy()
            return
          }
          // Resume from where the user paused (if anywhere) rather than from the persisted
          // `lastPlayedOffset`, which may be stale until the next background/persist trigger.
          let resumeOffset = self.currentTime
          await self.prepareToPlaySelectedItem(
            initialOffset: resumeOffset > 0 ? resumeOffset : nil,
            playImmediately: false
          )
        }
      }
      .store(in: &cancellables)
  }

  /// Sets up KVO observations for AVPlayer properties which trigger the `objectWillChange` publisher
  private func setupPlayerKeyPathObservation() {
    func subscriber<Value>(for keyPath: KeyPath<AVPlayer, Value>) -> AnyCancellable {
      objectWillChangeSubscriber(on: player, for: keyPath)
    }
    let timeControlStatusObservable = player.observe(\.timeControlStatus, options: [.new]) {
      [weak self] player, _ in
      let isWaiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
      Task { @MainActor in
        if isWaiting {
          _ = await self?.playOnFromSavedCopy()
        }
        await self?.updateSystemPlayer()
      }
    }
    cancellables.formUnion([
      subscriber(for: \.timeControlStatus),
      subscriber(for: \.allowsExternalPlayback),
      .init { timeControlStatusObservable.invalidate() },
    ])
  }

  /// Sets up KVO observations for AVPlayerItem properties which may trigger the `objectWillChange`
  /// publisher
  private func setupPlayerItemKeyPathObservation() {
    itemCancellables.removeAll()
    guard let item = currentItem else { return }
    func subscriber<Value>(for keyPath: KeyPath<AVPlayerItem, Value>) -> AnyCancellable {
      objectWillChangeSubscriber(on: item, for: keyPath)
    }
    let statusObservable = item.observe(\.status) { [weak self] _, _ in
      Task { @MainActor in
        await self?.updateSystemPlayer()
      }
    }
    itemCancellables.formUnion([
      subscriber(for: \.presentationSize),
      .init { statusObservable.invalidate() },
    ])
  }

  private func objectWillChangeSubscriber<Object: NSObject, Value>(
    on object: Object,
    for keyPath: KeyPath<Object, Value>
  ) -> AnyCancellable {
    let observation = object.publisher(for: keyPath, options: [.prior])
      .receive(on: RunLoop.main)
      .sink { [weak self] _ in
        self?.objectWillChange.send()
      }
    return observation
  }

  private var systemPlayerArtworkFetchTask: Task<Void, Error>?
  /// Fair Music Browser: the Lock Screen artwork of a song, once loaded (`updateSystemPlayer`).
  @MainActor private var systemPlayerArtwork: (itemID: PlaylistItem.ID, artwork: MPMediaItemArtwork?)?
  /// Fair Music Browser: what `updateSystemPlayer` last sent the Lock Screen.
  @MainActor private var lockScreenPosition: FairPlaybackStart.LockScreenPosition?
}

extension AVPlayer {
  fileprivate func addCancellablePeriodicTimeObserver(
    forInterval interval: TimeInterval,
    queue: DispatchQueue = .main,
    using block: @escaping @Sendable (CMTime) -> Void
  ) -> AnyCancellable {
    let observer = addPeriodicTimeObserver(
      forInterval: CMTime(value: Int64(interval), timescale: 1000),
      queue: queue,
      using: block
    )
    return .init {
      self.removeTimeObserver(observer)
    }
  }
}

// MARK: - System Media Player

extension PlayerModel {
  @MainActor private func updateSystemPlayer(loadArtwork: Bool = false) async {
    guard ownsNowPlaying else { return }
    guard let selectedItem else {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      lockScreenPosition = nil
      return
    }

    let mediaType: MPNowPlayingInfoMediaType =
      await currentItem?.isVideoTrackAvailable == true ? .video : .audio
    guard ownsNowPlaying, selectedItem.id == selectedItemID else { return }
    let parts = FairTitle.split(selectedItem.name)
    // A song just selected is at its start until its own item is in the player.
    let isLoaded = playerItemID == selectedItem.id && currentItem != nil
    let rate = isLoaded ? player.rate : 0
    let elapsed = FairPlaybackStart.lockScreenElapsed(
      isLoaded ? currentTime : 0,
      rate: rate,
      lastSent: lockScreenPosition
    )
    let nowPlayingInfo: [String: Any] = [
      MPNowPlayingInfoPropertyAssetURL: selectedItem.pageSrc.asURL as Any,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
      MPNowPlayingInfoPropertyMediaType: mediaType.rawValue,
      MPNowPlayingInfoPropertyPlaybackRate: rate,
      MPMediaItemPropertyArtist: parts.name ?? selectedItem.pageSrc.asURL?.baseDomain ?? "",
      MPMediaItemPropertyPlaybackDuration: isLoaded ? (duration.seconds ?? 0) : selectedItem.duration,
      MPMediaItemPropertyTitle: parts.title,
    ]

    MPRemoteCommandCenter.shared().do {
      // Music Browser: iOS shows ±seconds instead of Previous/Next when skip is enabled.
      $0.skipBackwardCommand.isEnabled = false
      $0.skipForwardCommand.isEnabled = false
      // Previous restarts the first song in the queue (`FairPlaybackStart`).
      $0.previousTrackCommand.isEnabled = true
      $0.nextTrackCommand.isEnabled = itemQueue.last != selectedItem.id || repeatMode != .none
      $0.changeRepeatModeCommand.currentRepeatType = repeatMode.repeatType
      $0.changeShuffleModeCommand.currentShuffleType = isShuffleEnabled ? .items : .off
      $0.changePlaybackRateCommand.supportedPlaybackRates = PlaybackSpeed.supportedSpeeds.map {
        NSNumber(value: $0.rate)
      }
      $0.ratingCommand.isEnabled = false
      $0.dislikeCommand.isEnabled = false
      $0.likeCommand.isEnabled = false
      $0.bookmarkCommand.isEnabled = false
    }

    // Fair Music Browser: this is the one place the Lock Screen's info is set, so the artwork,
    // which loads later, comes with the position as it is then, not as it was.
    let artwork =
      systemPlayerArtwork?.itemID == selectedItem.id ? systemPlayerArtwork?.artwork : nil
    MPNowPlayingInfoCenter.default().do {
      var info = ($0.nowPlayingInfo ?? [:]).merging(nowPlayingInfo, uniquingKeysWith: { $1 })
      info[MPMediaItemPropertyArtwork] = artwork
      $0.nowPlayingInfo = info
      lockScreenPosition = (elapsed, rate, .now)
      $0.playbackState = isPlaying ? .playing : currentItem != nil ? .paused : .stopped
    }

    // We only need to load artwork when the selected item changes
    if loadArtwork, let assetURL = URL(string: selectedItem.mediaSrc),
      let pageURL = URL(string: selectedItem.pageSrc)
    {
      systemPlayerArtworkFetchTask?.cancel()
      systemPlayerArtworkFetchTask = Task { [weak self, id = selectedItem.id] in
        let thumbnailLoader = MediaThumbnailLoader()
        try? await thumbnailLoader.loadThumbnail(assetURL: assetURL, pageURL: pageURL)
        try Task.checkCancellation()
        guard id == self?.selectedItemID else { return }
        // Fair Music Browser v3: the Lock Screen shows the same square sleeve as Music, and a
        // song without artwork gets its letterpress sleeve rather than a blank tile.
        let image =
          thumbnailLoader.image
          ?? FairSleeve.renderedImage(title: parts.title, subtitle: parts.name, side: 600)
        let artwork = image.map { image in
          MPMediaItemArtwork(boundsSize: image.size) { _ in
            image
          }
        }
        self?.systemPlayerArtwork = (id, artwork)
        await self?.updateSystemPlayer()
      }
    }
  }

  private func setupRemoteCommandCenterHandlers() {
    let center: MPRemoteCommandCenter = .shared()
    let commands: [MPRemoteCommand] = [
      center.pauseCommand,
      center.playCommand,
      center.stopCommand,
      center.togglePlayPauseCommand,
      center.seekBackwardCommand,
      center.seekForwardCommand,
      center.nextTrackCommand,
      center.previousTrackCommand,
      center.changeRepeatModeCommand,
      center.changeShuffleModeCommand,
      center.changePlaybackRateCommand,
      center.changePlaybackPositionCommand,
    ]
    remoteTargets.formUnion(
      commands.map {
        $0.addCancellableTarget { [weak self] event in
          self?.handleControlCenterCommand(event) ?? .noSuchContent
        }
      }
    )
  }

  private func handleControlCenterCommand(
    _ event: MPRemoteCommandEvent
  ) -> MPRemoteCommandHandlerStatus {
    guard ownsNowPlaying else { return .noSuchContent }
    let center: MPRemoteCommandCenter = .shared()
    switch event.command {
    case center.pauseCommand:
      pause()
    case center.playCommand:
      play()
    case center.stopCommand:
      stop()
    case center.togglePlayPauseCommand:
      if isPlaying {
        pause()
      } else {
        play()
      }
    case center.seekBackwardCommand:
      Task { await seekBackwards() }
    case center.seekForwardCommand:
      Task { await seekForwards() }
    case center.previousTrackCommand:
      Task { await playPreviousItem() }
    case center.nextTrackCommand:
      Task { await playNextItem() }
    case center.changeRepeatModeCommand:
      if let repeatType = (event as? MPChangeRepeatModeCommandEvent)?.repeatType,
        let repeatMode = RepeatMode(repeatType: repeatType)
      {
        Task(priority: .userInitiated) { @MainActor in
          self.repeatMode = repeatMode
        }
      }
    case center.changeShuffleModeCommand:
      if let shuffleType = (event as? MPChangeShuffleModeCommandEvent)?.shuffleType {
        Task(priority: .userInitiated) { @MainActor in
          isShuffleEnabled = shuffleType != .off
        }
      }
    case center.changePlaybackRateCommand:
      if let playbackRate = (event as? MPChangePlaybackRateCommandEvent)?.playbackRate,
        let supportedSpeed = PlaybackSpeed.supportedSpeeds.first(where: { $0.rate == playbackRate })
      {
        Task(priority: .userInitiated) { @MainActor in
          playbackSpeed = supportedSpeed
        }
      }
    case center.changePlaybackPositionCommand:
      if let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime {
        Task(priority: .userInitiated) {
          await seek(to: position, accurately: true)
        }
      }
    default:
      break
    }
    return .success
  }
}

extension MPRemoteCommand {
  fileprivate func addCancellableTarget(
    handler: @escaping (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus
  ) -> AnyCancellable {
    let handle = addTarget(handler: handler)
    return .init {
      self.removeTarget(handle)
    }
  }
}

extension PlayerModel.RepeatMode {
  init?(repeatType: MPRepeatType) {
    switch repeatType {
    case .off: self = .none
    case .one: self = .one
    case .all: self = .all
    @unknown default: return nil
    }
  }
  var repeatType: MPRepeatType {
    switch self {
    case .none: return .off
    case .one: return .one
    case .all: return .all
    }
  }
}

extension PlayerModel {
  var playerForTesting: AVPlayer { player }
}

#if DEBUG
extension PlayerModel {
  static let preview: PlayerModel = .init(mediaStreamer: nil, initialPlaybackInfo: nil)
}
#endif
