// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Data
import DesignSystem
import SwiftUI

/// Fair Music Browser: Up next in full, the queue in the order it plays (shuffled when shuffle is
/// on, a mix's own songs for a mix), from the playing song on. Tapping a song plays it in this
/// queue.
struct FairUpNextList: View {
  @ObservedObject var playerModel: PlayerModel
  var folders: [PlaylistFolder]
  var nowPlaying: FairNowPlaying.Current?
  var onPlaylistUpdated: () -> Void

  @State private var items: [PlaylistItem] = []

  var body: some View {
    PlaylistItemList(
      items: items,
      folders: folders,
      selectedFolderID: playerModel.selectedFolderID,
      selectedItemID: $playerModel.selectedItemID,
      nowPlaying: nowPlaying,
      onItemSelected: { item in
        Task {
          if playerModel.selectedItemID == item.id {
            await playerModel.seek(to: 0, accurately: true)
            playerModel.play()
          } else {
            playerModel.selectedItemID = item.id
            await playerModel.prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
          }
        }
      },
      onPlaylistUpdated: onPlaylistUpdated
    )
    .task(id: playerModel.selectedItemID) {
      items = queueFromSelectedItem()
    }
  }

  /// The selected song and the songs after it, in play order.
  private func queueFromSelectedItem() -> [PlaylistItem] {
    let queue = playerModel.itemQueue
    let start = playerModel.selectedItemID.flatMap { queue.firstIndex(of: $0) } ?? 0
    // One fetch for the folder's songs; a song from elsewhere is read on its own.
    let folder = playerModel.selectedItemID.flatMap { PlaylistItem.getItem(id: $0)?.playlistFolder }
    let folderItems = Dictionary(
      PlaylistItem.getItems(parentFolder: folder).map { ($0.id, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    return queue[start...].compactMap { folderItems[$0] ?? PlaylistItem.getItem(id: $0) }
  }
}
