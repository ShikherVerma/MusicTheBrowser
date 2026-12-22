// Copyright (c) 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import BraveShared
import BraveUI
import Data
import DesignSystem
import Foundation
import Playlist
import Strings
import SwiftUI

struct PlaylistItemList: View {
  var items: [PlaylistItem]
  var folders: [PlaylistFolder]
  var selectedFolderID: PlaylistFolder.ID
  @Binding var selectedItemID: PlaylistItem.ID?
  /// What plays now: its row is marked (`FairNowPlaying`).
  var nowPlaying: FairNowPlaying.Current?
  var onItemSelected: (PlaylistItem) -> Void
  var onPlaylistUpdated: () -> Void

  @Environment(\.openTabURL) private var openTabURL
  // Fair Music Browser v2: keep states live in one place so the header can read them too.
  @ObservedObject private var status = FairLibraryStatus.shared

  init(
    items: [PlaylistItem],
    folders: [PlaylistFolder],
    selectedFolderID: PlaylistFolder.ID,
    selectedItemID: Binding<PlaylistItem.ID?>,
    nowPlaying: FairNowPlaying.Current?,
    onItemSelected: @escaping (PlaylistItem) -> Void,
    onPlaylistUpdated: @escaping () -> Void
  ) {
    self.items = items
    self.folders = folders
    self.selectedFolderID = selectedFolderID
    self._selectedItemID = selectedItemID
    self.nowPlaying = nowPlaying
    self.onItemSelected = onItemSelected
    self.onPlaylistUpdated = onPlaylistUpdated
  }

  var body: some View {
    LazyVStack(alignment: .leading, spacing: 0) {
      ForEach(items) { item in
        // Fair Music Browser v2: every row shows its keep state (DESIGN 4.3); a failed copy
        // retries on tap and an uncopied song can't play offline.
        let keepState = status.keepState(for: item)
        let needsInternet = status.needsInternet(item)
        Button {
          if keepState == .failed {
            status.retry(item)
          } else {
            onItemSelected(item)
          }
        } label: {
          PlaylistItemView(
            title: item.name,
            assetURL: URL(string: item.mediaSrc),
            pageURL: URL(string: item.pageSrc),
            duration: .init(item.duration),
            isSelected: nowPlaying?.itemID == item.id,
            isPlaying: nowPlaying?.isPlaying == true,
            cacheState: {
              if keepState == .failed { return .failed }
              if needsInternet { return .needsInternet }
              switch keepState {
              case .keeping(let fraction): return .downloading(percentComplete: fraction)
              case .kept: return .completed
              case .notKept: return .notKept
              case .failed: return .failed
              }
            }()
          )
          .padding(.horizontal, 20)
          .padding(.vertical, 8)
          .frame(minHeight: 68)
          .background(FairSleeveTheme.paper)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(needsInternet && keepState != .failed)
        .onAppear {
          // FIXME: Move this logic out of the UI and into PlaylistManager on item add
          // This is currently how the current UI functions but it would be better not to do it
          PlaylistManager.shared.getAssetDuration(item: .init(item: item)) { _ in }
          if let uuid = item.uuid { status.rowAppeared(uuid) }
        }
        .onDisappear {
          if let uuid = item.uuid { status.rowDisappeared(uuid) }
        }
        .contextMenu {
          // Mirror the badge's source of truth: only offer "Remove offline data" when the cached file
          // actually exists on disk. Otherwise we'd offer to remove a phantom download for an item whose bookmark
          // survived but whose file was wiped (e.g. by iOS reclaiming `com.apple.UserManagedAssets*`). Cache-first manages the cache automatically
          if let uuid = item.uuid, status.cacheStates[uuid] == .cached,
            !FeatureList.kPlaylistCacheFirstEnabled.enabled
          {
            Button {
              Task { @MainActor in
                await PlaylistManager.shared.deleteCache(item: .init(item: item))
              }
            } label: {
              Label(Strings.Playlist.removeOfflineData, braveSystemImage: "leo.cloud.off")
            }
          } else if FeatureList.kPlaylistOfflineCacheEnabled.enabled {
            Button {
              PlaylistManager.shared.download(item: .init(item: item))
            } label: {
              Label(Strings.Playlist.saveOfflineData, braveSystemImage: "leo.cloud.download")
            }
          }
          Divider()
          if let url = URL(string: item.pageSrc) {
            Button {
              openTabURL(url)
            } label: {
              Label(Strings.Playlist.openInNewTab, braveSystemImage: "leo.browser.mobile-tab-new")
            }
            Button {
              openTabURL(url, privateMode: true)
            } label: {
              Label(
                Strings.Playlist.openInNewPrivateTab,
                braveSystemImage: "leo.product.private-window"
              )
            }
            ShareLink(item: url) {
              Label(Strings.Playlist.share, braveSystemImage: "leo.share.macos")
            }
            Divider()
          }
          if folders.count > 1 {
            Picker(
              selection: Binding(
                get: { item.playlistFolder?.id ?? selectedFolderID },
                set: {
                  PlaylistItem.moveItems(items: [item.objectID], to: $0) {
                    onPlaylistUpdated()
                  }
                }
              )
            ) {
              ForEach(folders, id: \.objectID) { folder in
                Label(folder.title ?? "", braveSystemImage: "leo.product.playlist")
                  .tag(folder.id)
              }
            } label: {
              Label(Strings.Playlist.moveMenuItemTitle, braveSystemImage: "leo.folder.exchange")
            }
            .pickerStyle(.menu)
          }
          Button(role: .destructive) {
            Task {
              await PlaylistManager.shared.delete(item: .init(item: item))
              if selectedItemID == item.id {
                selectedItemID = nil
              }
              onPlaylistUpdated()
            }
          } label: {
            Label(Strings.Playlist.deleteItem, braveSystemImage: "leo.trash")
          }
        }
        Rectangle()
          .fill(FairSleeveTheme.line)
          .frame(height: 1)
          .padding(.horizontal, 20)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .task(id: items.map(\.id)) {
      await status.load(items)
    }
    .onReceive(PlaylistManager.shared.downloadStateChanged) { output in
      if output.state == .cached, let item = items.first(where: { $0.uuid == output.id }) {
        PlaylistManager.shared.getAssetDuration(item: .init(item: item)) { _ in }
      }
    }
  }
}
