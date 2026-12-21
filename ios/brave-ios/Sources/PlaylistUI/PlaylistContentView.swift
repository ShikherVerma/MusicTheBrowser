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

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

  @Environment(\.fairMusicActions) private var fairMusicActions

  // Fair Music Browser v2: the drawer isn't used (the library scrolls as one page), but
  // PlaylistSplitView still wants a detent.
  @State private var selectedDetent: PlaylistSheetDetent = .large
  @State private var isNewPlaylistAlertPresented: Bool = false
  @State private var isEditModePresented: Bool = false
  @State private var newPlaylistName: String = ""
  @State private var isPopulatingNewPlaylist: Bool = false
  @State private var isPresentingSearch: Bool = false
  // Fair Music Browser v2: Now Playing covers the library and the switch strip (DESIGN 3.2).
  @State private var isNowPlayingPresented: Bool = false
  @State private var isUpNextPresented: Bool = false
  @State private var isRenamePlaylistAlertPresented: Bool = false
  @State private var isDeletePlaylistConfirmationPresented: Bool = false
  @State private var libraryHeaderHeight: CGFloat = 0
  @State private var isLibraryHeaderCollapsed: Bool = false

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
        // Fair Music Browser v2: a row plays in place; the mini player opens Now Playing.
        // FIXME: Move this into PlayerModel
        // Fair Music Browser v3: a song picked from a list plays that list, not a mix.
        playerModel.useFolderQueue()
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

  private var showsNowPlaying: Bool {
    isNowPlayingPresented && selectedItem != nil
  }

  private var isLibraryEmpty: Bool {
    PlaylistItem.count() == 0
  }

  /// Fair Music Browser v3: the header's Shuffle and Play play the whole library.
  private func playAll(shuffle: Bool) {
    guard let savedFolder = PlaylistFolder.getFolder(uuid: PlaylistFolder.savedFolderUUID) else {
      return
    }
    playerModel.selectedFolderID = savedFolder.id
    let items = PlaylistItem.getItems(parentFolder: savedFolder)
    let first = shuffle ? items.randomElement()?.id : items.first?.id
    guard let first else { return }
    playerModel.isShuffleEnabled = shuffle
    selectedItemIDBinding.wrappedValue = first
  }

  private func makeItemQueueForPlaylistUpdate() {
    // Update the queue to reflect updated playlist (a mix keeps its own songs)
    playerModel.makeItemQueue(selectedItemID: playerModel.selectedItemID)
  }

  public var body: some View {
    // Fair Music Browser v3: not clipped, so the library scrolls under the home indicator and Now
    // Playing's wash runs under the status bar.
    VStack(spacing: 0) {
      // Fair Music Browser v2: Music is the library, one scrolling page with the header on top
      // and the mini player at the bottom (DESIGN 4.3), or Now Playing, full screen and dark
      // (DESIGN 4.5). The drawer is hidden so the header scrolls away at large text sizes.
      PlaylistSplitView(selectedDetent: $selectedDetent, hidesSidebar: true) {
        EmptyView()
      } sidebarHeader: {
        EmptyView()
      } content: {
        if showsNowPlaying, let selectedItem {
          MediaContentView(
            model: playerModel,
            selectedItem: selectedItem,
            onUpNext: { isUpNextPresented = true }
          )
        } else {
          library
        }
      } toolbar: {
        if showsNowPlaying, let selectedItem {
          FairNowPlayingBar(model: playerModel, selectedItem: selectedItem) {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isNowPlayingPresented = false }
          }
        } else {
          HStack(spacing: 8) {
            libraryToolbar
          }
          // The library scrolls under the bar and the status bar, so the bar is paper edge to
          // edge and up to the top of the screen.
          .background {
            FairSleeveTheme.paper
              .padding(.horizontal, -32)
              .ignoresSafeArea(edges: .top)
          }
        }
      }
    }
    // Now Playing's Up next card runs on under the home indicator. The reader keeps the safe
    // area (ignoring it would zero `safeAreaInsets`), and the band is moved down into it, over
    // the card's shadow so there is no seam.
    .overlay {
      if showsNowPlaying && !isFullScreen {
        GeometryReader { proxy in
          FairSleeveTheme.raised
            .frame(height: proxy.safeAreaInsets.bottom)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .offset(y: proxy.safeAreaInsets.bottom)
        }
        .allowsHitTesting(false)
      }
    }
    .background(FairSleeveTheme.paper, ignoresSafeAreaEdges: .all)
    // Fair Music Browser v3: Music and Now Playing follow the system (paper or walnut); a
    // full-screen video is dark.
    .transformEnvironment(\.colorScheme) { scheme in
      if isFullScreen { scheme = .dark }
    }
    .preferredColorScheme(isFullScreen ? .dark : nil)
    .task {
      await playerModel.prepareItemQueue()
      if FairMusicLaunch.opensNowPlaying {
        FairMusicLaunch.opensNowPlaying = false
        isNowPlayingPresented = selectedItem != nil
      }
    }
    .onChange(of: playerModel.isPlaying, initial: true) { _, isPlaying in
      FairPlaybackSession.shared.notePlaying(isPlaying)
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
    }
    // Fair Music Browser v2: Up next in Now Playing shows the queue it plays from.
    .sheet(isPresented: $isUpNextPresented) {
      ScrollView {
        PlaylistSidebarList(
          folders: Array(folders),
          folderID: selectedFolderID,
          selectedItemID: selectedItemIDBinding,
          isPlaying: playerModel.isPlaying,
          onPlaylistUpdated: makeItemQueueForPlaylistUpdate
        )
      }
      .background(FairSleeveTheme.paper)
      .presentationDetents([.medium, .large])
      .presentationDragIndicator(.visible)
    }
    .editActions(
      for: selectedFolder,
      isDeletePlaylistConfirmationPresented: $isDeletePlaylistConfirmationPresented,
      isRenamePlaylistAlertPresented: $isRenamePlaylistAlertPresented
    )
    .sheet(isPresented: $isPresentingSearch) {
      SearchView(
        folders: Array(folders),
        selectedItemID: selectedItemIDBinding,
        selectedFolderID: $playerModel.selectedFolderID,
        isPlaying: playerModel.isPlaying,
        onPlaylistUpdated: makeItemQueueForPlaylistUpdate
      )
    }
    .onChange(of: selectedItemID) { _, newValue in
      if newValue == nil {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
          isNowPlayingPresented = false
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

extension PlaylistContentView {
  /// Fair Music Browser v3 "Sleeve": the library page. "Music" with Shuffle and Play, the
  /// shelf (Kept lately, Mixes, Playlists), then the songs of the selected list, and the mini
  /// player floating over the bottom.
  private var library: some View {
    ScrollViewReader { scroller in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          if let savedFolder = folders.first(where: { $0.uuid == PlaylistFolder.savedFolderUUID }) {
            PlaylistSidebarListHeader(selectedFolder: savedFolder, onPlayAll: playAll(shuffle:))
              .onGeometryChange(for: CGFloat.self, of: \.size.height) { libraryHeaderHeight = $0 }
          }
          if !isLibraryEmpty {
            FairMusicShelf(playerModel: playerModel, folders: Array(folders)) {
              withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
                scroller.scrollTo(Self.songsAnchor, anchor: .top)
              }
            }
            songsHeading
              .id(Self.songsAnchor)
              .padding(.top, 28)
          }
          PlaylistSidebarList(
            folders: Array(folders),
            folderID: selectedFolderID,
            selectedItemID: selectedItemIDBinding,
            isPlaying: playerModel.isPlaying,
            onPlaylistUpdated: makeItemQueueForPlaylistUpdate
          )
        }
      }
    }
    // When the header scrolls away "Music" moves into the bar (DESIGN 3.6).
    .onScrollGeometryChange(for: Bool.self) { geometry in
      geometry.contentOffset.y + geometry.contentInsets.top > max(44, libraryHeaderHeight - 64)
    } action: { _, isCollapsed in
      withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isLibraryHeaderCollapsed = isCollapsed }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      FairMiniPlayer(playerModel: playerModel) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isNowPlayingPresented = true }
      }
    }
    .background(FairSleeveTheme.paper)
  }

  private static let songsAnchor = "FairMusic.songs"

  /// "All songs", or a playlist's name with a way back to all songs.
  private var songsHeading: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(folderTitle)
        .fairSerif(23, relativeTo: .title2)
        .foregroundStyle(FairSleeveTheme.ink)
        .accessibilityAddTraits(.isHeader)
      Spacer()
      if selectedFolderID != PlaylistFolder.savedFolderUUID {
        Button(Strings.FairMusicUI.allSongs) {
          playerModel.selectedFolderID = PlaylistFolder.savedFolderUUID
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(FairSleeveTheme.accent)
        .frame(minHeight: 44)
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 4)
  }

  private var folderTitle: String {
    guard let selectedFolder, selectedFolder.uuid != PlaylistFolder.savedFolderUUID else {
      return Strings.FairMusicUI.allSongs
    }
    return selectedFolder.title ?? Strings.FairMusicUI.allSongs
  }

  /// Fair Music Browser v3: "‹ Browse" leading goes back to the browser; search and More (Edit,
  /// New playlist, Settings) trailing.
  @ViewBuilder private var libraryToolbar: some View {
    Button {
      dismiss()
    } label: {
      HStack(spacing: 4) {
        Image(systemName: "chevron.left")
          .font(.system(size: 20, weight: .medium))
        Text(FairModeStrings.browse)
          .font(.body.weight(.medium))
      }
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .foregroundStyle(FairSleeveTheme.ink)
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    .accessibilityIdentifier("FairMusic.browse")
    Spacer()
    if isLibraryHeaderCollapsed {
      Text(Strings.FairMusicUI.musicTitle)
        .fairSerif(17)
        .foregroundStyle(FairSleeveTheme.ink)
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .transition(.opacity)
      Spacer()
    }
    Button {
      isPresentingSearch = true
    } label: {
      Label(Strings.Playlist.searchTitle, systemImage: "magnifyingglass")
        .labelStyle(.iconOnly)
        .font(.system(size: 20))
        .frame(width: 44, height: 44)
        .contentShape(.rect)
    }
    .disabled(isLibraryEmpty)
    Menu {
      Button {
        isEditModePresented = true
      } label: {
        Label(Strings.Playlist.editPlaylistShortTitle, braveSystemImage: "leo.edit.pencil")
      }
      .disabled(selectedFolder?.playlistItems?.isEmpty != false)
      Button {
        isNewPlaylistAlertPresented = true
      } label: {
        Label(Strings.Playlist.newPlaylistButtonTitle, braveSystemImage: "leo.plus.add")
      }
      if let selectedFolder, selectedFolder.uuid != PlaylistFolder.savedFolderUUID {
        Button {
          isRenamePlaylistAlertPresented = true
        } label: {
          Label(Strings.Playlist.renamePlaylist, braveSystemImage: "leo.edit.pencil")
        }
        Button(role: .destructive) {
          isDeletePlaylistConfirmationPresented = true
        } label: {
          Label(Strings.Playlist.deletePlaylist, braveSystemImage: "leo.trash")
        }
      }
      if let onOpenSettings = fairMusicActions.onOpenSettings {
        Divider()
        Button {
          onOpenSettings()
        } label: {
          Label(Strings.FairMusicUI.settings, braveSystemImage: "leo.settings")
        }
      }
    } label: {
      Label(Strings.FairMusicUI.more, systemImage: "ellipsis")
        .labelStyle(.iconOnly)
        .font(.system(size: 20))
        .frame(width: 44, height: 44)
        .contentShape(.rect)
    }
  }
}
