// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Combine
import Data
import Foundation
import Network
import Playlist

// Fair Music Browser v2: what each song's copy is doing, for the row states, the library's
// status line and Now Playing (DESIGN 4.3, 4.5). Reads Brave's download publishers; changes
// nothing in the download engine.
@MainActor
final class FairLibraryStatus: ObservableObject {
  static let shared = FairLibraryStatus()

  enum KeepState: Equatable {
    /// The copy runs; 0...1.
    case keeping(Double)
    case kept
    /// The copy failed this session; a tap retries.
    case failed
    /// No local copy and none running: it streams, so it needs internet.
    case notKept
  }

  @Published private(set) var cacheStates: [String: PlaylistDownloadManager.CacheState] = [:]
  @Published private(set) var progress: [String: Double] = [:]
  @Published private(set) var failedIDs: Set<String> = []
  @Published private(set) var isOffline = false
  /// Songs still keeping whose rows are scrolled out of view.
  @Published private(set) var offscreenKeepingCount = 0

  private var visibleIDs: Set<String> = []
  private var cancellables: Set<AnyCancellable> = []
  private let pathMonitor = NWPathMonitor()

  private init() {
    PlaylistManager.shared.downloadStateChanged
      .receive(on: DispatchQueue.main)
      .sink { [weak self] output in
        self?.apply(id: output.id, state: output.state, didFail: output.error != nil)
      }
      .store(in: &cancellables)
    PlaylistManager.shared.downloadProgressUpdated
      .receive(on: DispatchQueue.main)
      .sink { [weak self] output in
        guard let self else { return }
        // PlaylistDownloadManager reports 0...100.
        progress[output.id] = min(1, max(0, output.percentComplete / 100))
        if cacheStates[output.id] != .inProgress {
          cacheStates[output.id] = .inProgress
          failedIDs.remove(output.id)
          updateOffscreenKeepingCount()
        }
      }
      .store(in: &cancellables)
    pathMonitor.pathUpdateHandler = { [weak self] path in
      let isOffline = path.status != .satisfied
      guard let self else { return }
      Task { @MainActor in
        if self.isOffline != isOffline { self.isOffline = isOffline }
      }
    }
    pathMonitor.start(queue: DispatchQueue(label: "com.shikherverma.musicbrowser.fair-path"))
  }

  private func apply(id: String, state: PlaylistDownloadManager.CacheState, didFail: Bool) {
    cacheStates[id] = state
    if state != .inProgress { progress[id] = nil }
    if state == .invalid && didFail {
      failedIDs.insert(id)
      FairReviewPrompt.noteKeepProblem()
    } else {
      failedIDs.remove(id)
    }
    updateOffscreenKeepingCount()
  }

  /// Reads the cache state of songs not seen yet this session, and again of songs last read
  /// without a copy: a copy that finished just before the read can still look missing there.
  func load(_ items: [PlaylistItem]) async {
    for uuid in items.compactMap(\.uuid)
    where cacheStates[uuid] == nil || (cacheStates[uuid] == .invalid && !failedIDs.contains(uuid)) {
      cacheStates[uuid] = await PlaylistManager.shared.cacheState(for: uuid)
    }
    updateOffscreenKeepingCount()
  }

  func keepState(for item: PlaylistItem) -> KeepState {
    guard let uuid = item.uuid else { return .notKept }
    if failedIDs.contains(uuid) { return .failed }
    switch cacheStates[uuid] {
    case .inProgress: return .keeping(progress[uuid] ?? 0)
    case .cached: return .kept
    case .invalid: return .notKept
    case nil: return item.cachedData?.isEmpty == false ? .kept : .notKept
    }
  }

  /// Whether `item` can't play right now: offline with no local copy.
  func needsInternet(_ item: PlaylistItem) -> Bool {
    guard isOffline else { return false }
    switch keepState(for: item) {
    case .kept: return false
    case .keeping, .failed, .notKept: return true
    }
  }

  func retry(_ item: PlaylistItem) {
    if let uuid = item.uuid { failedIDs.remove(uuid) }
    PlaylistManager.shared.download(item: .init(item: item))
  }

  func rowAppeared(_ uuid: String) {
    visibleIDs.insert(uuid)
    updateOffscreenKeepingCount()
  }

  func rowDisappeared(_ uuid: String) {
    visibleIDs.remove(uuid)
    updateOffscreenKeepingCount()
  }

  private func updateOffscreenKeepingCount() {
    let count = cacheStates.filter { $0.value == .inProgress && !visibleIDs.contains($0.key) }.count
    if count != offscreenKeepingCount { offscreenKeepingCount = count }
  }
}
