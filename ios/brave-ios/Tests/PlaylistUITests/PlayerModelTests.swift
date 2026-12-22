// Copyright (c) 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import Foundation
import Network
import Preferences
import TestHelpers
import UIKit
import XCTest

@testable import Data
@testable import Playlist
@testable import PlaylistUI

class PlayerModelTests: CoreDataTestCase {

  override func setUp() async throws {
    try await super.setUp()

    Preferences.Playlist.firstLoadAutoPlay.value = false
    Preferences.Playlist.lastPlayedItemUrl.value = nil
    Preferences.Playlist.playbackLeftOff.value = false
    Preferences.Playlist.isShuffleEnabled.value = false
    Preferences.Playlist.repeatMode.value = 0
    Preferences.Playlist.fairLastQueueTitle.value = nil
    Preferences.Playlist.fairLastQueueItems.value = []
  }

  private func addFolder() async throws -> PlaylistFolder {
    return try await withCheckedThrowingContinuation { continuation in
      PlaylistFolder.addFolder(title: "Folder") { id in
        guard let folder = PlaylistFolder.getFolder(uuid: id) else {
          continuation.resume(throwing: NSError())
          return
        }
        continuation.resume(returning: folder)
      }
    }
  }

  @MainActor private func addMockItems(count: Int = 10, to folder: PlaylistFolder) async {
    let infos: [PlaylistInfo] = (0..<count).map { i in
      .init(
        name: "Item \(i)",
        src: "https://\(i).com",
        pageSrc: "blob://\(i)",
        pageTitle: "Title \(i)",
        mimeType: "",
        duration: 0.0,
        lastPlayedOffset: 0,
        detected: false,
        dateAdded: .now,
        tagId: UUID().uuidString,
        order: Int32(i),
        isInvisible: false
      )
    }
    let testVideoData = try! Bundle.module.url(
      forResource: "Big_Buck_Bunny_360_10s_1MB",
      withExtension: "mp4"
    )!.bookmarkData()
    await withCheckedContinuation { continuation in
      PlaylistItem.addItems(infos, folderUUID: folder.uuid, cachedData: testVideoData) {
        continuation.resume()
      }
    }
  }

  // MARK: - Queue

  /// Tests the empty state for when there are no items in the queue, the selected folder should
  /// default to the predefined "play later" folder
  @MainActor func testEmptyQueue() async throws {
    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedFolderID, PlaylistFolder.savedFolderUUID)
    XCTAssertNil(playerModel.selectedItemID)
  }

  /// Tests basic queue construction to ensure ordering follows order & date added
  @MainActor func testStandardQueueOrdering() async throws {
    let folder = try await addFolder()
    await addMockItems(to: folder)

    let itemsIDs = PlaylistItem.getItems(parentFolder: folder).map(\.id)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    XCTAssertEqual(Array(playerModel.itemQueue), itemsIDs)
  }

  /// Tests the queue when a given item is selected which shouldn't affect the queue since a user
  /// could go back and forth anyways
  @MainActor func testItemSelectedQueueOrdering() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let itemsIDs = PlaylistItem.getItems(parentFolder: folder).map(\.id)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    playerModel.selectedItemID = itemsIDs[4]
    await playerModel.prepareItemQueue()

    XCTAssertEqual(Array(playerModel.itemQueue), itemsIDs)
  }

  /// Tests that shuffle mode appropriately shuffles the queue and when there is a selected item
  /// places said item at the top of the qeuue
  @MainActor func testShuffledQueueOrdering() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 100, to: folder)

    let itemsIDs = PlaylistItem.getItems(parentFolder: folder).map(\.id)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()
    XCTAssertEqual(Array(playerModel.itemQueue), itemsIDs)

    // Setting shuffle is enabled should re-make the queue
    playerModel.isShuffleEnabled = true

    XCTAssertNotEqual(Array(playerModel.itemQueue), itemsIDs)

    // Making an shuffled item queue with a selected item should insert that item at the start
    // of the queue
    playerModel.makeItemQueue(selectedItemID: itemsIDs[5])
    XCTAssertEqual(playerModel.itemQueue.first, itemsIDs[5])
  }

  /// Tests that if you create a player model with initial playback info, that initial playback info
  /// is used to automatically select an item
  @MainActor func testPreparingWithInitialPlaybackInfo() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)
    let initialPlaybackInfo: PlayerModel.InitialPlaybackInfo = .init(
      itemUUID: try XCTUnwrap(items[5].uuid),
      timestamp: 0
    )

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: initialPlaybackInfo)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, items[5].id)
    XCTAssertEqual(playerModel.selectedFolderID, try XCTUnwrap(items[5].playlistFolder).id)
  }

  /// Tests that if you create a player model with initial playback info and last played item info,
  /// that initial playback info should be used to automatically select an item over the last played
  /// item.
  @MainActor func testPreparingWithInitialPlaybackInfoAndLastPlayedItem() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)
    let initialPlaybackInfo: PlayerModel.InitialPlaybackInfo = .init(
      itemUUID: try XCTUnwrap(items[5].uuid),
      timestamp: 0
    )

    Preferences.Playlist.lastPlayedItemUrl.value = items[6].pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: initialPlaybackInfo)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, items[5].id)
    XCTAssertEqual(playerModel.selectedFolderID, try XCTUnwrap(items[5].playlistFolder).id)
  }

  /// Tests playing the next item in the queue with repeat mode off
  @MainActor func testPlayNextItemRepeatModeOff() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let itemsIDs = PlaylistItem.getItems(parentFolder: folder).map(\.id)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    playerModel.repeatMode = .none
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.itemQueue.first, itemsIDs.first)
    XCTAssertEqual(playerModel.selectedItemID, itemsIDs.first)

    await playerModel.playNextItem()

    XCTAssertEqual(playerModel.selectedItemID, itemsIDs[1])
  }

  /// Tests playing the next item in the queue with repeat mode off while playing the final item in
  /// the queue
  @MainActor func testPlayNextItemLastItemRepeatModeOff() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)

    let playerModel = PlayerModel(
      mediaStreamer: nil,
      initialPlaybackInfo: .init(
        itemUUID: try XCTUnwrap(items[9].uuid),
        timestamp: 0
      )
    )
    playerModel.repeatMode = .none
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, items[9].id)
    XCTAssertFalse(playerModel.canPlayNextItem)

    await playerModel.playNextItem()

    // Playing the final item doesn't deselect the item, just pauses it.
    XCTAssertEqual(playerModel.selectedItemID, items[9].id)
  }

  /// Tests playing the next item in the queue with repeat mode set to one item
  @MainActor func testPlayNextItemRepeatModeOne() async throws {
    let folder = try await addFolder()
    await addMockItems(to: folder)

    let itemsIDs = PlaylistItem.getItems(parentFolder: folder).map(\.id)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()
    playerModel.repeatMode = .one

    XCTAssertEqual(playerModel.itemQueue.first, itemsIDs.first)
    XCTAssertEqual(playerModel.selectedItemID, itemsIDs.first)

    await playerModel.playNextItem()

    XCTAssertEqual(playerModel.selectedItemID, itemsIDs.first)
    XCTAssertTrue(playerModel.canPlayNextItem)

    await playerModel.playNextItem()

    XCTAssertEqual(playerModel.selectedItemID, itemsIDs.first)
  }

  /// Tests playing the next item in the queue with repeat mode set to all items
  @MainActor func testPlayNextItemRepeatModeAll() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)

    let playerModel = PlayerModel(
      mediaStreamer: nil,
      initialPlaybackInfo: .init(
        itemUUID: try XCTUnwrap(items[8].uuid),
        timestamp: 0
      )
    )
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()
    playerModel.repeatMode = .all

    XCTAssertEqual(playerModel.selectedItemID, items[8].id)
    XCTAssertTrue(playerModel.canPlayNextItem)

    await playerModel.playNextItem()

    XCTAssertEqual(playerModel.selectedItemID, items[9].id)
    XCTAssertTrue(playerModel.canPlayNextItem)

    await playerModel.playNextItem()

    XCTAssertEqual(playerModel.selectedItemID, items.first?.id)
  }

  /// Tests playing the previous item from the start of the queue which should just restart
  /// the current item
  @MainActor func testPlayPreviousItemFromStartOfQueue() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let itemsIDs = PlaylistItem.getItems(parentFolder: folder).map(\.id)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, itemsIDs.first)

    await playerModel.seek(to: 1, accurately: true)
    XCTAssertNotEqual(playerModel.currentTime, 0, accuracy: 0.1)

    await playerModel.playPreviousItem()
    XCTAssertEqual(playerModel.selectedItemID, itemsIDs.first)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  /// Tests playing the previous item successfully from somewhere other than the first item in the
  /// queue
  @MainActor func testPlayPreviousItem() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)

    let playerModel = PlayerModel(
      mediaStreamer: nil,
      initialPlaybackInfo: .init(
        itemUUID: try XCTUnwrap(items[1].uuid),
        timestamp: 0
      )
    )
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, items[1].id)

    await playerModel.playPreviousItem()
    XCTAssertEqual(playerModel.selectedItemID, items.first?.id)
  }

  /// Tests that if there is a last played item it is pre-selected upon preparing the item queue
  @MainActor func testLastPlayedItemPreference() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)

    Preferences.Playlist.lastPlayedItemUrl.value = items[5].pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, items[5].id)
    XCTAssertEqual(playerModel.selectedFolderID, try XCTUnwrap(items[5].playlistFolder).id)
  }

  /// Fair Music Browser: after a relaunch the song that was open continues where it was
  @MainActor func testResumingPlaybackFromLastPlayedOffset() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 1, to: folder)

    let item = try XCTUnwrap(PlaylistItem.getItems(parentFolder: folder).first)
    await setLastPlayedOffset(3, of: item)
    Preferences.Playlist.lastPlayedItemUrl.value = item.pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.currentTime, 3, accuracy: 0.1)
  }

  // MARK: - Fair Music Browser: songs start at 0:00

  @MainActor private func setLastPlayedOffset(_ offset: TimeInterval, of item: PlaylistItem) async {
    await withCheckedContinuation { continuation in
      item.lastPlayedOffset = offset
      PlaylistItem.updateItem(.init(item: item)) { _ in
        continuation.resume()
      }
    }
  }

  /// A queue of the 10 s test video, each song with a saved offset of 6 s, and Brave's old
  /// "resume where left off" preference on (as on existing installs).
  @MainActor private func preparedModelWithSavedOffsets(
    startingAt index: Int = 0
  ) async throws -> (PlayerModel, [PlaylistItem]) {
    Preferences.Playlist.playbackLeftOff.value = true
    let folder = try await addFolder()
    await addMockItems(count: 4, to: folder)
    let items = PlaylistItem.getItems(parentFolder: folder)
    for item in items { await setLastPlayedOffset(6, of: item) }
    let playerModel = PlayerModel(
      mediaStreamer: nil,
      initialPlaybackInfo: .init(itemUUID: try XCTUnwrap(items[index].uuid), timestamp: 0)
    )
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()
    XCTAssertEqual(playerModel.selectedItemID, items[index].id)
    return (playerModel, items)
  }

  @MainActor func testNextStartsAtZeroDespiteASavedOffset() async throws {
    let (playerModel, items) = try await preparedModelWithSavedOffsets()
    await playerModel.seek(to: 4, accurately: true)
    // The end of a song (autoplay) and the Lock Screen's Next call the same `playNextItem`.
    await playerModel.playNextItem()
    XCTAssertEqual(playerModel.selectedItemID, items[1].id)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  @MainActor func testPreviousStartsAtZeroDespiteASavedOffset() async throws {
    let (playerModel, items) = try await preparedModelWithSavedOffsets(startingAt: 1)
    await playerModel.seek(to: 1, accurately: true)
    await playerModel.playPreviousItem()
    XCTAssertEqual(playerModel.selectedItemID, items[0].id)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  @MainActor func testPreviousPastThreeSecondsRestartsTheSong() async throws {
    let (playerModel, items) = try await preparedModelWithSavedOffsets(startingAt: 1)
    await playerModel.seek(to: 5, accurately: true)
    await playerModel.playPreviousItem()
    XCTAssertEqual(playerModel.selectedItemID, items[1].id)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  @MainActor func testTappingASongStartsAtZero() async throws {
    let (playerModel, items) = try await preparedModelWithSavedOffsets()
    playerModel.selectedItemID = items[2].id
    await playerModel.prepareToPlaySelectedItem(initialOffset: nil, playImmediately: false)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  @MainActor func testRepeatAllStartsTheFirstSongAtZero() async throws {
    let (playerModel, items) = try await preparedModelWithSavedOffsets(startingAt: 3)
    playerModel.repeatMode = .all
    await playerModel.seek(to: 4, accurately: true)
    await playerModel.playNextItem()
    XCTAssertEqual(playerModel.selectedItemID, items[0].id)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  @MainActor func testRelaunchKeepsOnlyTheOpenSongsPosition() async throws {
    Preferences.Playlist.playbackLeftOff.value = false
    let folder = try await addFolder()
    await addMockItems(count: 4, to: folder)
    let items = PlaylistItem.getItems(parentFolder: folder)
    await setLastPlayedOffset(4, of: items[1])
    await setLastPlayedOffset(6, of: items[2])
    Preferences.Playlist.lastPlayedItemUrl.value = items[1].pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()
    XCTAssertEqual(playerModel.selectedItemID, items[1].id)
    XCTAssertEqual(playerModel.currentTime, 4, accuracy: 0.1)

    await playerModel.playNextItem()
    XCTAssertEqual(playerModel.selectedItemID, items[2].id)
    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
  }

  @MainActor func testMidSongRefreshKeepsThePosition() async throws {
    let (playerModel, _) = try await preparedModelWithSavedOffsets()
    await playerModel.seek(to: 4, accurately: true)
    // What the cache-refresh observer does: prepare again at the current position.
    await playerModel.prepareToPlaySelectedItem(
      initialOffset: playerModel.currentTime,
      playImmediately: false
    )
    XCTAssertEqual(playerModel.currentTime, 4, accuracy: 0.1)
  }

  func testPreviousRule() {
    XCTAssertEqual(
      FairPlaybackStart.previousAction(currentTime: 10, isFirstInQueue: false),
      .restartCurrent
    )
    XCTAssertEqual(
      FairPlaybackStart.previousAction(currentTime: 1, isFirstInQueue: false),
      .previousItem
    )
    XCTAssertEqual(
      FairPlaybackStart.previousAction(currentTime: 1, isFirstInQueue: true),
      .restartCurrent
    )
    XCTAssertNil(FairPlaybackStart.relaunchOffset(0))
    XCTAssertEqual(FairPlaybackStart.relaunchOffset(60), 60)
  }

  /// fair-qa round 3, B6: Previous restarted a song at 0:00 but the Lock Screen kept counting
  /// from the old position, because the system drops an update within about 0.01 s of the last.
  func testEveryRestartReachesTheLockScreen() {
    let start = Date(timeIntervalSinceReferenceDate: 0)
    let later = start.addingTimeInterval(12)
    XCTAssertEqual(FairPlaybackStart.lockScreenElapsed(0, rate: 1, lastSent: nil, now: later), 0)
    // Restarted 12 s after the song was sent at 0:00: just past the last position.
    let restart = FairPlaybackStart.lockScreenElapsed(0, rate: 1, lastSent: (0, 1, start), now: later)
    XCTAssertEqual(restart, 0.05, accuracy: 0.001)
    // Restarted again 12 s later: 0:00 is far enough from that one, and then past 0:00 again.
    XCTAssertEqual(
      FairPlaybackStart.lockScreenElapsed(0, rate: 1, lastSent: (restart, 1, later), now: later + 12),
      0
    )
    XCTAssertEqual(
      FairPlaybackStart.lockScreenElapsed(0, rate: 1, lastSent: (0, 1, later + 12), now: later + 24),
      0.05,
      accuracy: 0.001
    )
    // An update right after the last one, a paused song, or another position: sent as it is.
    XCTAssertEqual(
      FairPlaybackStart.lockScreenElapsed(0.2, rate: 1, lastSent: (0.18, 1, start), now: start + 0.02),
      0.2
    )
    XCTAssertEqual(FairPlaybackStart.lockScreenElapsed(0, rate: 0, lastSent: (0, 0, start), now: later), 0)
    XCTAssertEqual(FairPlaybackStart.lockScreenElapsed(42, rate: 1, lastSent: (0, 1, start), now: later), 42)
  }

  /// fair-qa round 3, F15: after a relaunch Music shows the song that was open, paused where it
  /// was.
  @MainActor func testRelaunchShowsTheLastSongPaused() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 3, to: folder)
    let items = PlaylistItem.getItems(parentFolder: folder)
    await setLastPlayedOffset(4, of: items[1])
    Preferences.Playlist.lastPlayedItemUrl.value = items[1].pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()
    XCTAssertEqual(playerModel.selectedItemID, items[1].id)
    XCTAssertTrue(playerModel.fairShowsMiniPlayer)
    XCTAssertFalse(playerModel.isPlaying)
    XCTAssertEqual(playerModel.currentTime, 4, accuracy: 0.1)
  }

  /// A song selected only because it is first in the library isn't remembered as the last song.
  @MainActor func testASongOnlySelectedIsNotRemembered() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 2, to: folder)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()
    XCTAssertNotNil(playerModel.selectedItemID)
    XCTAssertFalse(playerModel.fairRestoredLastSong)
    playerModel.persistPlaybackTimeForSelectedItem(0)
    XCTAssertNil(Preferences.Playlist.lastPlayedItemUrl.value)
  }

  /// The song that plays is saved while it plays, without the app leaving the foreground: a
  /// relaunch after the app was closed brings back the song last heard, where it was.
  @MainActor func testThePlayingSongIsSavedWhileItPlays() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 2, to: folder)
    let items = PlaylistItem.getItems(parentFolder: folder)
    Preferences.Playlist.lastPlayedItemUrl.value = items[0].pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()
    defer { playerModel.stop() }
    playerModel.playerLayer.player?.automaticallyWaitsToMinimizeStalling = false

    // The next song starts playing: it is the last song from then on.
    await playerModel.playNextItem()
    XCTAssertEqual(playerModel.selectedItemID, items[1].id)
    for _ in 0..<20 where Preferences.Playlist.lastPlayedItemUrl.value != items[1].pageSrc {
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTAssertEqual(Preferences.Playlist.lastPlayedItemUrl.value, items[1].pageSrc)

    // Its position is saved as it moves on.
    await playerModel.seek(to: 6, accurately: true)
    var offset: TimeInterval = 0
    for _ in 0..<20 {
      try await Task.sleep(for: .milliseconds(100))
      DataController.viewContext.refreshAllObjects()
      offset = PlaylistItem.getItem(id: items[1].id)?.lastPlayedOffset ?? 0
      if offset >= 6 { break }
    }
    XCTAssertGreaterThanOrEqual(offset, 6)
  }

  /// A song played from a mix comes back in that mix after a relaunch; a song picked from the
  /// library comes back in its folder.
  @MainActor func testRelaunchBringsBackTheQueueTheSongPlayedFrom() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 4, to: folder)
    let items = PlaylistItem.getItems(parentFolder: folder)

    let first = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    first.selectedFolderID = folder.id
    await first.prepareItemQueue()
    await first.playQueue([items[3].id, items[1].id], title: "Mix", shuffle: false)
    first.stop()
    XCTAssertEqual(Preferences.Playlist.fairLastQueueTitle.value, "Mix")
    Preferences.Playlist.lastPlayedItemUrl.value = items[3].pageSrc

    let relaunched = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await relaunched.prepareItemQueue()
    XCTAssertEqual(relaunched.selectedItemID, items[3].id)
    XCTAssertEqual(relaunched.customQueueTitle, "Mix")
    XCTAssertEqual(Array(relaunched.itemQueue), [items[3].id, items[1].id])

    relaunched.useFolderQueue()
    XCTAssertNil(Preferences.Playlist.fairLastQueueTitle.value)
    let again = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await again.prepareItemQueue()
    XCTAssertNil(again.customQueueTitle)
    XCTAssertEqual(Array(again.itemQueue), items.map(\.id))
  }

  /// Tests that playback is correctly saved when the app resigns being active
  @MainActor func testSavingPlaybackOnAppResign() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 1, to: folder)

    Preferences.Playlist.playbackLeftOff.value = true

    let item = try XCTUnwrap(PlaylistItem.getItems(parentFolder: folder).first)
    XCTAssertEqual(item.lastPlayedOffset, 0)
    // Music's song: the one open when the app last closed.
    Preferences.Playlist.lastPlayedItemUrl.value = item.pageSrc

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.currentTime, 0, accuracy: 0.1)
    await playerModel.seek(to: 3, accurately: true)
    XCTAssertEqual(playerModel.currentTime, 3, accuracy: 0.1)

    // The seek saves the position too (`setupLastSongRemembering`), so more than one save comes;
    // the expectations wait for the next one, from the resign.
    let mergeExpectation = expectation(description: "merge")
    mergeExpectation.assertForOverFulfill = false
    let saveExpectation = expectation(
      forNotification: .NSManagedObjectContextDidSave,
      object: nil
    ) { notification in
      DispatchQueue.main.async {
        DataController.viewContext.mergeChanges(fromContextDidSave: notification)
        mergeExpectation.fulfill()
      }
      return true
    }
    saveExpectation.assertForOverFulfill = false

    NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)

    await fulfillment(of: [mergeExpectation, saveExpectation], timeout: 1)

    let lastPlayedOffset = try XCTUnwrap(PlaylistItem.getItem(id: item.id)?.lastPlayedOffset)
    XCTAssertEqual(lastPlayedOffset, 3, accuracy: 0.1)
  }

  /// Test having both an initial offset passed in and the playbackLeftOff preference being enabled
  @MainActor func testResumingPlaybackWithBothLastPlayedOffsetAndInitialItem() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    Preferences.Playlist.playbackLeftOff.value = true

    let items = PlaylistItem.getItems(parentFolder: folder)
    await withCheckedContinuation { continuation in
      items[0].lastPlayedOffset = 3
      PlaylistItem.updateItem(.init(item: items[0])) { _ in
        continuation.resume()
      }
    }

    let initialItemOffset: TimeInterval = 2
    let playerModel = PlayerModel(
      mediaStreamer: nil,
      initialPlaybackInfo: .init(
        itemUUID: try XCTUnwrap(items[1].uuid),
        timestamp: initialItemOffset
      )
    )
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.selectedItemID, items[1].id)
    // Initial item takes precedence
    XCTAssertEqual(playerModel.currentTime, initialItemOffset, accuracy: 0.1)
  }

  @MainActor func testPersistedShuffleMode() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    var playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.isShuffleEnabled, false)

    playerModel.isShuffleEnabled = true

    playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.isShuffleEnabled, true)
    XCTAssertEqual(Preferences.Playlist.isShuffleEnabled.value, true)
  }

  @MainActor func testPersistedRepeatMode() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    var playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.repeatMode, .none)

    playerModel.repeatMode = .all

    playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    await playerModel.prepareItemQueue()

    XCTAssertEqual(playerModel.repeatMode, .all)
    XCTAssertEqual(Preferences.Playlist.repeatMode.value, PlayerModel.RepeatMode.all.rawValue)
  }

  // MARK: - Fair Music Browser: a song opened while it is still being kept

  /// The saved copy of the server's song.
  private func copyData() throws -> Data {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
    try StallingMediaServer.song.write(to: file)
    addTeardownBlock { try? FileManager.default.removeItem(at: file) }
    return try file.bookmarkData()
  }

  @MainActor private func isPlayingTheCopy(_ playerModel: PlayerModel) -> Bool {
    (playerModel.playerForTesting.currentItem?.asset as? AVURLAsset)?.url.isFileURL == true
      && playerModel.isPlaying
  }

  @MainActor private func wait(
    _ playerModel: PlayerModel,
    for what: String,
    seconds: TimeInterval = 15,
    until condition: () -> Bool
  ) async throws {
    let end = Date.now + seconds
    while !condition() {
      guard Date.now < end else {
        let player = playerModel.playerForTesting
        return XCTFail(
          """
          Timed out waiting for \(what): timeControlStatus \(player.timeControlStatus.rawValue), \
          rate \(player.rate), item status \(player.currentItem?.status.rawValue ?? -1), \
          at \(playerModel.currentTime), \(String(describing: player.currentItem?.error))
          """
        )
      }
      try await Task.sleep(for: .milliseconds(50))
    }
  }

  /// A song without a copy, playing from the web; its stream stops arriving after 12 s.
  @MainActor private func modelStreamingAnUncopiedSong() async throws -> (PlayerModel, PlaylistItem) {
    let server = try await StallingMediaServer()
    addTeardownBlock { server.stop() }
    let folder = try await addFolder()
    let info = PlaylistInfo(
      name: "Being kept",
      src: server.url.absoluteString,
      pageSrc: "https://example.com/song",
      pageTitle: "Being kept",
      mimeType: "audio",
      duration: 60,
      lastPlayedOffset: 0,
      detected: true,
      dateAdded: .now,
      tagId: UUID().uuidString,
      order: 0,
      isInvisible: false
    )
    await withCheckedContinuation { continuation in
      PlaylistItem.addItems([info], folderUUID: folder.uuid, cachedData: nil) {
        continuation.resume()
      }
    }
    let item = try XCTUnwrap(PlaylistItem.getItem(uuid: info.tagId))
    let playerModel = PlayerModel(
      mediaStreamer: StoredStreamStreamer(),
      initialPlaybackInfo: .init(itemUUID: info.tagId, timestamp: 0)
    )
    addTeardownBlock { @MainActor in playerModel.stop() }
    await playerModel.prepareItemQueue()
    // The first test to ask may be told that the device is offline.
    for _ in 0..<20 where playerModel.playerForTesting.currentItem == nil {
      try await Task.sleep(for: .milliseconds(100))
      await playerModel.prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
    }
    try await wait(playerModel, for: "the song to play from the web") {
      playerModel.isPlaying && playerModel.currentTime > 0.5
    }
    return (playerModel, item)
  }

  @MainActor private func waitForStall(_ playerModel: PlayerModel) async throws -> TimeInterval {
    await playerModel.seek(to: 10, accurately: true)
    try await wait(playerModel, for: "the stream to stall") {
      playerModel.playerForTesting.timeControlStatus == .waitingToPlayAtSpecifiedRate
    }
    return playerModel.currentTime
  }

  /// The song stands still because its stream stopped; when its copy is saved, it goes on from
  /// the copy, where it was.
  @MainActor func testASongStandingStillGoesOnOnceItsCopyIsSaved() async throws {
    let (playerModel, item) = try await modelStreamingAnUncopiedSong()
    let stalledAt = try await waitForStall(playerModel)
    let uuid = try XCTUnwrap(item.uuid)
    PlaylistItem.updateCache(uuid: uuid, pageSrc: item.pageSrc, cachedData: try copyData()) {
      PlaylistManager.shared.onDownloadStateChanged(
        id: uuid, state: .cached, displayName: nil, error: nil
      )
    }
    try await wait(playerModel, for: "the copy to play on", seconds: 5) {
      isPlayingTheCopy(playerModel) && playerModel.currentTime > stalledAt + 0.5
    }
  }

  /// The copy was saved while the stream still played; the stream stalls later.
  @MainActor func testAStallAfterTheCopyWasSavedGoesOnFromTheCopy() async throws {
    let (playerModel, item) = try await modelStreamingAnUncopiedSong()
    PlaylistItem.updateCache(
      uuid: try XCTUnwrap(item.uuid), pageSrc: item.pageSrc, cachedData: try copyData()
    )
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertFalse(isPlayingTheCopy(playerModel))
    await playerModel.seek(to: 10, accurately: true)
    try await wait(playerModel, for: "the copy to play on") {
      isPlayingTheCopy(playerModel) && playerModel.currentTime > 12.5
    }
  }

  /// Nothing told the player that the copy was saved: Play and the song's row (`play()`) use it.
  @MainActor func testPlayUsesTheCopyOfASongStandingStill() async throws {
    let (playerModel, item) = try await modelStreamingAnUncopiedSong()
    let stalledAt = try await waitForStall(playerModel)
    PlaylistItem.updateCache(
      uuid: try XCTUnwrap(item.uuid), pageSrc: item.pageSrc, cachedData: try copyData()
    )
    try await Task.sleep(for: .milliseconds(500))
    playerModel.play()
    try await wait(playerModel, for: "the copy to play on", seconds: 5) {
      isPlayingTheCopy(playerModel) && playerModel.currentTime > stalledAt + 0.5
    }
  }

  /// Pause and Play of a song without a copy keep its stream.
  @MainActor func testPlayKeepsTheStreamOfASongWithoutACopy() async throws {
    let (playerModel, _) = try await modelStreamingAnUncopiedSong()
    let streamed = playerModel.playerForTesting.currentItem
    playerModel.pause()
    playerModel.play()
    try await wait(playerModel, for: "the stream to play on", seconds: 5) { playerModel.isPlaying }
    XCTAssertTrue(playerModel.playerForTesting.currentItem === streamed)
  }

  // MARK: - Playback

  /// Tests basic item playback controls such as play, pause, seek
  @MainActor func testBasicItemPlaybackControls() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 1, to: folder)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    defer {
      playerModel.stop()
    }

    // Required for the player to actually play immediately in unit tests
    playerModel.playerLayer.player?.automaticallyWaitsToMinimizeStalling = false

    playerModel.play()
    XCTAssertTrue(playerModel.isPlaying)

    await playerModel.seek(to: 5, accurately: true)
    XCTAssertEqual(playerModel.currentTime, 5, accuracy: 0.1)

    playerModel.pause()
    XCTAssertFalse(playerModel.isPlaying)
  }

  /// Tests the sleep timer pausing playback when the date condition passes
  @MainActor func testSleepTimerDateCondition() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()

    defer {
      playerModel.stop()
    }

    // Required for the player to actually play immediately in unit tests
    playerModel.playerLayer.player?.automaticallyWaitsToMinimizeStalling = false

    playerModel.play()
    XCTAssertTrue(playerModel.isPlaying)

    playerModel.sleepTimerCondition = .date(.now + 0.25)
    try await Task.sleep(for: .milliseconds(300))

    XCTAssertFalse(playerModel.isPlaying)
  }

  /// Tests the sleep timer pausing playback when item playback completion condition passes
  @MainActor func testSleepTimerEndOfItemCondition() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 10, to: folder)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    await playerModel.prepareItemQueue()
    XCTAssertEqual(playerModel.selectedItemID, playerModel.itemQueue.first)

    defer {
      playerModel.stop()
    }

    // Required for the player to actually play immediately in unit tests
    playerModel.playerLayer.player?.automaticallyWaitsToMinimizeStalling = false

    XCTAssertFalse(playerModel.isPlaying)
    playerModel.play()
    XCTAssertTrue(playerModel.isPlaying)

    playerModel.sleepTimerCondition = .itemPlaybackCompletion

    let didPlayToEndTime = expectation(
      forNotification: AVPlayerItem.didPlayToEndTimeNotification,
      object: nil
    )
    await playerModel.seek(to: try XCTUnwrap(playerModel.duration.seconds) - 0.1, accurately: true)
    await fulfillment(of: [didPlayToEndTime], timeout: 1)

    XCTAssertFalse(playerModel.isPlaying)
    XCTAssertEqual(playerModel.selectedItemID, playerModel.itemQueue.first)
  }

  /// Tests that the player model immediately plays the item when the auto play preference is true
  @MainActor func testAutoPlay() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 1, to: folder)

    Preferences.Playlist.firstLoadAutoPlay.value = true

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    // Required for the player to actually play immediately in unit tests
    playerModel.playerLayer.player?.automaticallyWaitsToMinimizeStalling = false
    await playerModel.prepareItemQueue()

    defer {
      playerModel.stop()
    }

    XCTAssertTrue(playerModel.isPlaying)
    XCTAssertEqual(playerModel.selectedItemID, playerModel.itemQueue.first)
  }

  @MainActor func testDurationAvailableOnLoad() async throws {
    let folder = try await addFolder()
    await addMockItems(count: 1, to: folder)

    let items = PlaylistItem.getItems(parentFolder: folder)

    let playerModel = PlayerModel(mediaStreamer: nil, initialPlaybackInfo: nil)
    playerModel.selectedFolderID = folder.id
    playerModel.selectedItemID = items[0].id
    // Required for the player to actually play immediately in unit tests
    playerModel.playerLayer.player?.automaticallyWaitsToMinimizeStalling = false
    await playerModel.prepareToPlaySelectedItem(initialOffset: 0, playImmediately: false)

    let status = playerModel.playerForTesting.currentItem?.asset.status(of: .duration)
    switch status {
    case .loaded:
      break
    default:
      XCTFail("Duration should already be loaded, but is currently \(String(describing: status))")
    }
  }
}

/// Streams a song from its stored address, as a song whose copy isn't saved yet.
private final class StoredStreamStreamer: PlaylistMediaStreamer {
  private struct NoWebLoaderFactory: PlaylistWebLoaderFactory {
    func makeWebLoader() -> any PlaylistWebLoader { fatalError("The stored address is used") }
  }

  init() {
    super.init(playerView: UIView(), webLoaderFactory: NoWebLoaderFactory())
  }

  override func loadMediaStreamingAsset(_ item: PlaylistInfo) async throws -> PlaylistInfo {
    item
  }
}

/// A loopback web server with a minute of silence, which stops sending after 12 s of it and
/// leaves the connection open.
private final class StallingMediaServer: @unchecked Sendable {
  private static let bytesPerSecond = 44100 * 2
  /// A mono 16-bit WAV file.
  static let song: Data = {
    var file = Data()
    func append<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) }
    }
    let size = UInt32(bytesPerSecond * 60)
    file.append(Data("RIFF".utf8))
    append(size + 36)
    file.append(Data("WAVEfmt ".utf8))
    append(UInt32(16))
    append(UInt16(1))  // PCM
    append(UInt16(1))  // mono
    append(UInt32(44100))
    append(UInt32(bytesPerSecond))
    append(UInt16(2))
    append(UInt16(16))
    file.append(Data("data".utf8))
    append(size)
    file.append(Data(count: Int(size)))
    return file
  }()

  private let listener: NWListener
  private let queue: DispatchQueue
  private var connections: [NWConnection] = []
  let url: URL

  init() async throws {
    let queue = DispatchQueue(label: "StallingMediaServer")
    self.queue = queue
    let parameters = NWParameters.tcp
    parameters.requiredInterfaceType = .loopback
    let listener = try NWListener(using: parameters, on: .any)
    self.listener = listener
    let port: NWEndpoint.Port = try await withCheckedThrowingContinuation { continuation in
      listener.newConnectionHandler = { $0.cancel() }
      listener.stateUpdateHandler = { state in
        switch state {
        case .ready:
          listener.stateUpdateHandler = nil
          continuation.resume(returning: listener.port!)
        case .failed(let error):
          listener.stateUpdateHandler = nil
          continuation.resume(throwing: error)
        default: break
        }
      }
      listener.start(queue: queue)
    }
    url = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port.rawValue)/song.wav"))
    listener.newConnectionHandler = { [weak self] in self?.accept($0) }
  }

  func stop() {
    listener.cancel()
    queue.sync { connections.forEach { $0.cancel() } }
  }

  private func accept(_ connection: NWConnection) {
    connections.append(connection)
    connection.start(queue: queue)
    receiveRequest(on: connection)
  }

  private func receiveRequest(on connection: NWConnection) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) {
      [weak self] content, _, _, error in
      guard let self, let content, error == nil else { return }
      respond(to: String(decoding: content, as: UTF8.self), on: connection)
      receiveRequest(on: connection)
    }
  }

  private func respond(to request: String, on connection: NWConnection) {
    let song = Self.song
    let range = request.firstMatch(of: #/(?i)range: bytes=(\d+)-(\d*)/#)
    let first = range.flatMap { Int($0.1) } ?? 0
    let last = min(range.flatMap { Int($0.2) } ?? song.count - 1, song.count - 1)
    var response = Data(
      """
      HTTP/1.1 \(range == nil ? "200 OK" : "206 Partial Content")\r
      Content-Type: audio/wav\r
      Accept-Ranges: bytes\r
      Content-Range: bytes \(first)-\(last)/\(song.count)\r
      Content-Length: \(last - first + 1)\r
      \r

      """.utf8
    )
    // The player first reads a little of the start and the end of the file; only the song itself
    // stops arriving.
    let isProbe = last - first < 100_000
    let end = isProbe ? last + 1 : min(last + 1, Self.bytesPerSecond * 12)
    if first < end { response.append(song[first..<end]) }
    connection.send(content: response, completion: .contentProcessed { _ in })
  }
}
