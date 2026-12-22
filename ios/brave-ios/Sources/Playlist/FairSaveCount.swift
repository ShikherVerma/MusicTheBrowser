// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Combine
import CoreData
import Data
import Foundation

// Fair Music Browser: the free limit counts the songs kept in the library now (owner 22 Dec:
// things people keep and reuse count what exists now). A song counts once its copy is on the
// phone; failed, duplicate and "needs internet" rows don't, and deleting a song gives its slot
// back. Songs whose copy is still being made hold their slot, and reservations keep concurrent
// detector callbacks within the limit. Nothing already kept is ever removed or locked over the
// limit: only new saves are refused. Undo-remove is not a new save and reserves nothing.
// The lifetime counter of earlier builds (`Preferences.Playlist.savedSongCount` and its Keychain
// copy) stays in storage untouched and gates nothing.
public struct FairSaveBudget {
  /// Songs whose copy is on the phone now.
  public private(set) var keptCount: Int
  /// Saves whose add is in flight.
  private var pending: Set<String> = []
  /// Added songs whose copy is still being made.
  private var keeping: Set<String> = []

  public init(keptCount: Int) { self.keptCount = max(0, keptCount) }

  public mutating func reserve(id: String, limit: Int, unlocked: Bool) -> Bool {
    guard !pending.contains(id),
      unlocked || keptCount + keeping.count + pending.count < limit
    else { return false }
    pending.insert(id)
    return true
  }

  /// The add for `id` finished. `keepingItemID` is the new song, whose copy now holds the slot;
  /// nil when nothing was created.
  public mutating func finish(id: String, keepingItemID: String?) {
    guard pending.remove(id) != nil else { return }
    if let keepingItemID { keeping.insert(keepingItemID) }
  }

  /// A song's copy ended. A kept copy counts at once, before the library is counted again.
  public mutating func copyEnded(itemID: String, kept: Bool) {
    guard keeping.remove(itemID) != nil else { return }
    if kept { keptCount += 1 }
  }

  /// The library was counted again (a copy finished, a song was deleted).
  public mutating func libraryCounted(keptCount: Int) {
    self.keptCount = max(0, keptCount)
  }

  public func containsPending(id: String) -> Bool { pending.contains(id) }
}

@MainActor
public final class FairSaveCount: ObservableObject {
  public static let shared = FairSaveCount()
  /// Songs kept in the library now: the number Settings, the unlock sheet and the library show.
  @Published public private(set) var count: Int
  private var budget: FairSaveBudget
  private var cancellables: Set<AnyCancellable> = []

  public var limit: Int {
    #if DEBUG
    let override = UserDefaults.standard.integer(forKey: "FairFreeSongLimit")
    if override > 0 { return override }
    #endif
    return 1_000
  }

  private init() {
    let kept = PlaylistItem.keptCount()
    count = kept
    budget = FairSaveBudget(keptCount: kept)
    // Copies finish and songs are deleted on background contexts; count after each save.
    NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave)
      .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
      .sink { [weak self] _ in
        MainActor.assumeIsolated { self?.countLibrary() }
      }
      .store(in: &cancellables)
    PlaylistManager.shared.downloadStateChanged
      .receive(on: RunLoop.main)
      .sink { [weak self] change in
        guard change.state != .inProgress else { return }
        MainActor.assumeIsolated {
          self?.budget.copyEnded(itemID: change.id, kept: change.state == .cached)
          self?.publish()
        }
      }
      .store(in: &cancellables)
  }

  private func countLibrary() {
    budget.libraryCounted(keptCount: PlaylistItem.keptCount())
    publish()
  }

  private func publish() {
    if count != budget.keptCount { count = budget.keptCount }
  }

  public func reserve(id: String, unlocked: Bool) -> Bool {
    budget.reserve(id: id, limit: limit, unlocked: unlocked)
  }

  public func isPending(id: String) -> Bool { budget.containsPending(id: id) }

  /// The add for reservation `id` finished; `itemID` is the song it created, if any.
  public func finish(id: String, itemID: String?) {
    budget.finish(id: id, keepingItemID: itemID)
  }
}
