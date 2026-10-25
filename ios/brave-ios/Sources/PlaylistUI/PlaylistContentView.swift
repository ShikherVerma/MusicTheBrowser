// Copyright (c) 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import BraveUI
import CoreData
import Data
import DesignSystem
import Foundation
import Playlist
import Preferences
import Strings
import SwiftUI

struct PlaylistContentView: View {
  @ObservedObject var playerModel: PlayerModel

  @Environment(\.dismiss) private var dismiss
  @Environment(\.isFullScreen) private var isFullScreen
  @Environment(\.toggleFullScreen) private var toggleFullScreen

  @FetchRequest(
    sortDescriptors: [
      .init(keyPath: \PlaylistFolder.order, ascending: true),
      .init(keyPath: \PlaylistFolder.dateAdded, ascending: false),
    ],
    predicate: .init(format: "sharedFolderUrl == nil")
  ) private var folders: FetchedResults<PlaylistFolder>

  @State private var selectedDetent: PlaylistSheetDetent = .anchor(.mediaControls)
  @State private var isNewPlaylistAlertPresented: Bool = false
  @State private var isEditModePresented: Bool = false
  @State private var newPlaylistName: String = ""
  @State private var isPopulatingNewPlaylist: Bool = false
  @State private var isPresentingSearch: Bool = false

  private var selectedItemID: PlaylistItem.ID? {
    playerModel.selectedItemID
  }

  private var selectedFolderID: PlaylistFolder.ID {
    playerModel.selectedFolderID
  }

  private var selectedFolder: PlaylistFolder? {
    folders.first(where: { $0.id == playerModel.selectedFolderID })
  }

  private var selectedItem: PlaylistItem? {
    playerModel.selectedItemID.flatMap { PlaylistItem.getItem(id: $0) }
  }

  private var selectedItemIDBinding: Binding<PlaylistItem.ID?> {
    Binding(
      get: {
        selectedItemID
      },
      set: { newValue in
        // Make the item queue prior to setting the `selectedItemID`, which will start playing
        // said item
        withAnimation(.snappy) {
          selectedDetent = .anchor(.mediaControls)
        }
        // FIXME: Move this into PlayerModel
        playerModel.makeItemQueue(selectedItemID: newValue)
        if selectedItemID == newValue {
          // Re-tap on the same item. Rewind to the start and play; `play()` re-prepares the asset if
          // a previous prepare left the player empty (e.g. cache missing and resolution failed, but the user
          // has since tapped "Save offline data").
          Task {
            await playerModel.seek(to: 0, accurately: true)
            playerModel.play()
          }
          return
        }
        playerModel.selectedItemID = newValue
        Task {
          await playerModel.prepareToPlaySelectedItem(initialOffset: nil, playImmediately: true)
        }
      }
    )
  }

  public var body: some View {
    // Music Browser: keep the drawer inside the content bounds, above the mode strip.
    VStack(spacing: 0) {
      PlaylistSplitView(selectedDetent: $selectedDetent, hidesSidebar: PlaylistItem.count() == 0) {
        PlaylistSidebarList(
          folders: Array(folders),
          folderID: selectedFolderID,
          selectedItemID: selectedItemIDBinding,
          isPlaying: playerModel.isPlaying,
          onPlaylistUpdated: {
            // Update the queue to reflect updated playlist
            playerModel.makeItemQueue(selectedItemID: selectedItemID)
          }
        )
      } sidebarHeader: {
        if let selectedFolder = selectedFolder {
          PlaylistSidebarListHeader(
            folders: Array(folders),
            selectedFolder: selectedFolder,
            selectedFolderID: $playerModel.selectedFolderID,
            isNewPlaylistAlertPresented: $isNewPlaylistAlertPresented,
            isEditModePresented: $isEditModePresented,
            onPlayAll: { shuffle in
              let items = PlaylistItem.getItems(parentFolder: selectedFolder)
              let first = shuffle ? items.randomElement()?.id : items.first?.id
              guard let first else { return }
              playerModel.isShuffleEnabled = shuffle
              selectedItemIDBinding.wrappedValue = first
            }
          )
        }
      } content: {
        ZStack {
          if let selectedItem {
            MediaContentView(
              model: playerModel,
              selectedItem: selectedItem
            )
            .playlistSheetDetents([.anchor(.mediaControls), .anchor(.mediaPlayer), .large])
          } else {
            PlaylistContentUnavailableView(isPlaylistEmpty: PlaylistItem.count() == 0)
              .playlistSheetDetents([.anchor(.emptyPlaylistContent), .large])
          }
        }
      } toolbar: {
        Text("Music")
          .fairFont(.heading02)
        Spacer()
        if playerModel.isPictureInPictureSupported {
          Button {
            playerModel.startPictureInPicture()
            dismiss()
          } label: {
            Label(
              Strings.Playlist.accessibilityEnterPictureInPicture,
              braveSystemImage: "leo.picture.in-picture"
            )
          }
          .labelStyle(.iconOnly)
          .transition(.opacity.animation(.default))
        }
        Button {
          isPresentingSearch = true
        } label: {
          Label(Strings.Playlist.searchTitle, braveSystemImage: "leo.search")
        }
        .labelStyle(.iconOnly)
      }
      .clipped()
      Divider()
      ModeSwitcher(selection: .music) { mode in
        if mode == .browse { dismiss() }
      }
      .padding(.horizontal, 80)
      .padding(.vertical, 8)
      .background(Color(braveSystemName: .pageBackground), ignoresSafeAreaEdges: .bottom)
    }
    .background(Color(braveSystemName: .pageBackground), ignoresSafeAreaEdges: .all)
    .preferredColorScheme(.dark)
    .task {
      await playerModel.prepareItemQueue()
      if selectedItem != nil {
        selectedDetent = .anchor(.mediaControls)
      } else {
        selectedDetent = .anchor(.emptyPlaylistContent)
      }
    }
    .onDisappear {
      playerModel.persistPlaybackTimeForSelectedItem(playerModel.currentTime)
    }
    .sheet(isPresented: $isEditModePresented) {
      if let selectedFolder {
        EditFolderView(folder: selectedFolder, folders: Array(folders)) {
          playerModel.makeItemQueue(selectedItemID: playerModel.selectedItemID)
        }
      }
    }
    .alert(Strings.Playlist.newPlaylistButtonTitle, isPresented: $isNewPlaylistAlertPresented) {
      TextField(Strings.Playlist.newPlaylistPlaceholder, text: $newPlaylistName)
      Button(role: .cancel) {
        newPlaylistName = ""
      } label: {
        Text(Strings.CancelString)
      }
      .keyboardShortcut(.cancelAction)
      Button {
        defer { newPlaylistName = "" }
        if newPlaylistName.isEmpty {
          // See comment below about .disabled modifier
          return
        }
        PlaylistFolder.addFolder(title: newPlaylistName) { uuid in
          playerModel.selectedFolderID = uuid
          if let defaultFolderItems = PlaylistFolder.getFolder(
            uuid: PlaylistFolder.savedFolderUUID
          )?.playlistItems, !defaultFolderItems.isEmpty {
            isPopulatingNewPlaylist = true
          }
        }
      } label: {
        Text(Strings.Playlist.createNewPlaylistButtonTitle)
      }
      .keyboardShortcut(.defaultAction)
      // Unfortunately we can't disable this button due to _many_ SwiftUI bugs.
      // - On iOS 16, the button simply does not get added to the alert at all.
      // - On iOS 17 (tested to 17.4), the button shows up but tapping it does not execute the
      //   action even when the button is enabled.
      // .disabled(newPlaylistName.isEmpty)
    }
    .alert(
      isPresented: $playerModel.error.isPresented,
      error: playerModel.error,
      actions: { error in
        Button {
          error.handler?()
        } label: {
          Text(Strings.OKString)
        }
      },
      message: { error in
        if let reason = error.failureReason {
          Text(reason)
        }
      }
    )
    .sheet(isPresented: $isPopulatingNewPlaylist) {
      PopulateNewPlaylistView(destinationFolder: selectedFolderID)
        .presentationDetents([.medium, .large])
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
    }
    .sheet(isPresented: $isPresentingSearch) {
      SearchView(
        folders: Array(folders),
        selectedItemID: selectedItemIDBinding,
        selectedFolderID: $playerModel.selectedFolderID,
        isPlaying: playerModel.isPlaying,
        onPlaylistUpdated: {
          playerModel.makeItemQueue(selectedItemID: playerModel.selectedItemID)
        }
      )
      .environment(\.colorScheme, .dark)
      .preferredColorScheme(.dark)
    }
    .onChange(of: selectedItemID) { _, newValue in
      if newValue == nil {
        withAnimation(.snappy) {
          selectedDetent = .anchor(.emptyPlaylistContent)
        }
        playerModel.stop()
        toggleFullScreen(explicitFullScreenMode: false)
        return
      }
    }
    .onChange(of: Array(folders)) { _, newValue in
      if !newValue.map(\.id).contains(selectedFolderID) {
        // Reset the selected folder if the user deletes the folder they had selected
        playerModel.selectedFolderID = PlaylistFolder.savedFolderUUID
      }
    }
  }
}

extension PlayerModel {
  /// Whether or not media is playing, for controls that can start playback without a selected item.
  ///
  /// Setting this to `true` without a selected item selects the first item in the item queue,
  /// otherwise this behaves like ``isPlaying``.
  @MainActor fileprivate var isPlayingCheckingSelectedItem: Bool {
    get { isPlaying }
    set {
      if newValue, selectedItemID == nil {
        selectedItemID = itemQueue.first
      } else {
        isPlaying = newValue
      }
    }
  }
}

extension PlaylistSheetDetent.DetentAnchorID {
  static let emptyPlaylistContent: Self = .init(id: "empty-playlist")
}

/// Shown when the use has no playlist item selected
struct PlaylistContentUnavailableView: View {
  var isPlaylistEmpty: Bool

  var body: some View {
    // Music Browser: the empty state remains readable in landscape and at AX5.
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Image(systemName: "music.note")
          .font(.system(size: 40, weight: .light))
          .foregroundStyle(Color(braveSystemName: .textSecondary))
        Text(isPlaylistEmpty ? "Your music lives here" : "Choose a song")
          .fairFont(.heading03)
        Text(
          isPlaylistEmpty
            ? Strings.Playlist.noMediaToPickFromEmptyState
            : Strings.Playlist.noMediaSelectedEmptyState
        )
        .fairFont(.body01)
        .foregroundStyle(Color(braveSystemName: .textSecondary))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(16)
      .playlistSheetDetentAnchor(id: .emptyPlaylistContent)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(Color(braveSystemName: .containerBackground))
  }
}

#if DEBUG
// swift-format-ignore
#Preview {
  VStack {
    PlaylistContentUnavailableView(isPlaylistEmpty: false)
    Divider()
    PlaylistContentUnavailableView(isPlaylistEmpty: true)
  }
}
#endif
