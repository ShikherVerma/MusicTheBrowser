// Copyright (c) 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import BraveShared
import BraveUI
import CoreData
import Data
import DesignSystem
import Foundation
import Playlist
import Preferences
import Strings
import SwiftUI

struct PlaylistSidebarList: View {
  var folders: [PlaylistFolder]
  var selectedFolderID: PlaylistFolder.ID
  @Binding var selectedItemID: PlaylistItem.ID?
  var isPlaying: Bool
  var onPlaylistUpdated: () -> Void

  @FetchRequest private var items: FetchedResults<PlaylistItem>

  init(
    folders: [PlaylistFolder],
    folderID: PlaylistFolder.ID,
    selectedItemID: Binding<PlaylistItem.ID?>,
    isPlaying: Bool,
    onPlaylistUpdated: @escaping () -> Void
  ) {
    self.folders = folders
    self.selectedFolderID = folderID
    self._items = FetchRequest<PlaylistItem>(
      sortDescriptors: [
        .init(keyPath: \PlaylistItem.order, ascending: true),
        .init(keyPath: \PlaylistItem.dateAdded, ascending: false),
      ],
      predicate: .init(format: "playlistFolder.uuid == %@", folderID)
    )
    self._selectedItemID = selectedItemID
    self.isPlaying = isPlaying
    self.onPlaylistUpdated = onPlaylistUpdated
  }

  var body: some View {
    LazyVStack(spacing: 0) {
      if items.isEmpty {
        PlaylistSidebarContentUnavailableView()
      }
      PlaylistItemList(
        items: Array(items),
        folders: folders,
        selectedFolderID: selectedFolderID,
        selectedItemID: $selectedItemID,
        isPlaying: isPlaying,
        onItemSelected: { item in
          selectedItemID = item.id
        },
        onPlaylistUpdated: onPlaylistUpdated
      )
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct PlaylistSidebarListHeader: View {
  var folders: [PlaylistFolder]
  var selectedFolder: PlaylistFolder
  @Binding var selectedFolderID: PlaylistFolder.ID
  @Binding var isNewPlaylistAlertPresented: Bool
  /// Fair Music Browser v2: a sheet is up in Music, so the rating ask waits (DESIGN 4.8).
  var isSheetPresented: Bool
  var onPlayAll: (Bool) -> Void

  // Music Browser: show the lifetime count only near the free limit.
  @ObservedObject private var saves = FairSaveCount.shared
  @ObservedObject private var unlock = FairUnlock.shared
  @ObservedObject private var status = FairLibraryStatus.shared
  @State private var isUnlockPresented = false
  @State private var showsAllKept = false
  @State private var isFirstSongNoticeVisible = false
  @State private var reviewTask: Task<Void, Never>?

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  @FetchRequest private var selectedFolderItems: FetchedResults<PlaylistItem>

  init(
    folders: [PlaylistFolder],
    selectedFolder: PlaylistFolder,
    selectedFolderID: Binding<PlaylistFolder.ID>,
    isNewPlaylistAlertPresented: Binding<Bool>,
    isSheetPresented: Bool,
    onPlayAll: @escaping (Bool) -> Void
  ) {
    self.folders = folders
    self.selectedFolder = selectedFolder
    self._selectedFolderID = selectedFolderID
    self._isNewPlaylistAlertPresented = isNewPlaylistAlertPresented
    self.isSheetPresented = isSheetPresented
    self.onPlayAll = onPlayAll
    self._selectedFolderItems = .init(
      sortDescriptors: [],
      predicate: .init(format: "playlistFolder.uuid == %@", selectedFolder.id)
    )
  }

  private var folderTitle: String {
    selectedFolder.uuid == PlaylistFolder.savedFolderUUID
      ? Strings.FairMusicUI.allMusic : (selectedFolder.title ?? Strings.FairMusicUI.allMusic)
  }

  /// From 900 songs until the unlock, the summary says how many free songs are left.
  private var isNearLimit: Bool {
    !unlock.isUnlocked && saves.count >= saves.limit * 9 / 10
  }

  private var hasKeptSong: Bool {
    selectedFolderItems.contains { status.keepState(for: $0) == .kept }
  }

  private var summary: String {
    let count = selectedFolderItems.count
    var parts = [
      count == 1
        ? Strings.FairMusicUI.songsOne
        : String(format: Strings.FairMusicUI.songsOther, count.formatted())
    ]
    let totalSeconds = selectedFolderItems.reduce(0.0) { total, item in
      // Skip infinite and max values (live streams).
      if !item.duration.isFinite || item.duration == .greatestFiniteMagnitude { return total }
      return total + item.duration
    }
    if totalSeconds >= 1 {
      let total = Duration.seconds(totalSeconds)
      parts.append(
        totalSeconds < 60 * 60
          ? total.formatted(.timestamp)
          : total.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
      )
    }
    if isNearLimit {
      parts.append(
        String(format: Strings.FairMusicUI.freeLeft, max(0, saves.limit - saves.count).formatted())
      )
    }
    return parts.joined(separator: " · ")
  }

  var body: some View {
    let isEmptyLibrary =
      selectedFolderItems.isEmpty && selectedFolder.uuid == PlaylistFolder.savedFolderUUID
    // Fair Music Browser v2: the library header (DESIGN 4.3): "Music", the playlist menu, one
    // summary line, a status line only when it adds something, and Shuffle / Play all. At
    // accessibility sizes "Music" is dropped and the playlist menu is the title (DESIGN 3.6).
    VStack(alignment: .leading, spacing: 0) {
      if !dynamicTypeSize.isAccessibilitySize {
        Text(Strings.FairMusicUI.musicTitle)
          .fairFont(.heading05)
          .foregroundStyle(Color(braveSystemName: .textPrimary))
          .dynamicTypeSize(...DynamicTypeSize.accessibility1)
          .accessibilityAddTraits(.isHeader)
          .padding(.bottom, 16)
      }
      if isFirstSongNoticeVisible {
        FairInlineNotification(
          kind: .success,
          systemImage: "checkmark.circle.fill",
          title: Strings.FairMusicUI.firstSongTitle,
          message: Strings.FairMusicUI.firstSongBody,
          onClose: closeFirstSongNotice
        )
        .padding(.bottom, 16)
      }
      if unlock.didUnlock {
        FairInlineNotification(
          kind: .success,
          systemImage: "checkmark.circle.fill",
          message: Strings.FairMusicUI.unlocked,
          onClose: { unlock.clearUnlockNotice() }
        )
        .padding(.bottom, 16)
      }
      if !isEmptyLibrary {
        folderMenu
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          FairNumberText(summary, token: .bodyCompact01)
            .foregroundStyle(Color(braveSystemName: .textSecondary))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, alignment: .leading)
          if isNearLimit {
            Button(Strings.FairMusicUI.unlock) { isUnlockPresented = true }
              .fairFont(.bodyCompact02)
              .foregroundStyle(Color(braveSystemName: .textInteractive))
              .frame(minHeight: 44)
          }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        statusLine
          .padding(.top, 4)
        if status.isOffline {
          FairInlineNotification(
            kind: .neutral,
            systemImage: "wifi.slash",
            message: Strings.FairMusicUI.offline
          )
          .padding(.top, 12)
        }
        if selectedFolderItems.count > 1 {
          FairButtonPair(
            secondary: .init(Strings.FairMusicUI.shuffle, systemImage: "shuffle") {
              onPlayAll(true)
            },
            primary: .init(Strings.FairMusicUI.playAll, systemImage: "play.fill") {
              onPlayAll(false)
            }
          )
          .padding(.top, 16)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .padding(.top, 8)
    .padding(.bottom, 16)
    .sheet(isPresented: $isUnlockPresented) { FairUnlockView() }
    .onAppear {
      let keptCount = saves.count
      showsAllKept = keptCount > Preferences.FairMusicUI.keptCountAtLastOpen.value
      Preferences.FairMusicUI.keptCountAtLastOpen.value = keptCount
      evaluateFirstSongMoment()
    }
    .onChange(of: hasKeptSong) { _, _ in
      evaluateFirstSongMoment()
    }
    .onDisappear {
      unlock.clearUnlockNotice()
      reviewTask?.cancel()
      reviewTask = nil
    }
  }

  private var folderMenu: some View {
    Menu {
      Picker("", selection: $selectedFolderID) {
        ForEach(folders, id: \.objectID) { folder in
          Label(
            folder.uuid == PlaylistFolder.savedFolderUUID
              ? Strings.FairMusicUI.allMusic : (folder.title ?? ""),
            braveSystemImage: "leo.product.playlist"
          )
          .tag(folder.id)
        }
      }
      .pickerStyle(.inline)
      Divider()
      Button {
        isNewPlaylistAlertPresented = true
      } label: {
        Label(Strings.Playlist.newPlaylistButtonTitle, braveSystemImage: "leo.plus.add")
      }
    } label: {
      HStack(spacing: 8) {
        Text(folderTitle)
          .fairFont(.heading02)
          .multilineTextAlignment(.leading)
        Image(systemName: "chevron.down")
          .font(.system(size: 14, weight: .semibold))
          .accessibilityHidden(true)
      }
      .foregroundStyle(Color(braveSystemName: .textPrimary))
      .frame(minHeight: 44)
      .contentShape(.rect)
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .accessibilityAddTraits(.isHeader)
  }

  @ViewBuilder private var statusLine: some View {
    let needInternetCount = selectedFolderItems.filter {
      switch status.keepState(for: $0) {
      case .notKept, .failed: return true
      case .kept, .keeping: return false
      }
    }.count
    if status.offscreenKeepingCount > 0 {
      HStack(spacing: 8) {
        ProgressView()
          .progressViewStyle(.circular)
          .controlSize(.mini)
          .tint(Color(braveSystemName: .textSecondary))
        FairNumberText(
          String(
            format: Strings.FairMusicUI.stillKeeping,
            status.offscreenKeepingCount.formatted()
          ),
          token: .bodyCompact01
        )
      }
      .foregroundStyle(Color(braveSystemName: .textSecondary))
    } else if needInternetCount > 0 {
      FairNumberText(
        String(format: Strings.FairMusicUI.needInternet, needInternetCount.formatted()),
        token: .bodyCompact01
      )
      .foregroundStyle(Color(braveSystemName: .textSecondary))
    } else if showsAllKept && hasKeptSong {
      HStack(spacing: 8) {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(Color(braveSystemName: .systemfeedbackSuccessIcon))
          .accessibilityHidden(true)
        Text(Strings.FairMusicUI.allKept)
          .fairFont(.bodyCompact01)
          .foregroundStyle(Color(braveSystemName: .textSecondary))
      }
    }
  }

  /// Fair Music Browser v2: the first kept song gets "Your first song is kept" once, then the
  /// rating ask 3 s later or as soon as the note is closed (DESIGN 4.8). A library from before
  /// v2 skips the note; its one ask comes 3 s into Music.
  private func evaluateFirstSongMoment() {
    guard hasKeptSong else { return }
    if !Preferences.FairMusicUI.didShowFirstSongNotice.value {
      Preferences.FairMusicUI.didShowFirstSongNotice.value = true
      if saves.count <= 3 {
        withAnimation(.snappy) { isFirstSongNoticeVisible = true }
      }
    }
    guard !Preferences.FairMusicUI.didRequestReview.value, reviewTask == nil else { return }
    reviewTask = Task {
      try? await Task.sleep(for: .seconds(3))
      guard !Task.isCancelled else { return }
      askForReview()
    }
  }

  private func closeFirstSongNotice() {
    withAnimation(.snappy) { isFirstSongNoticeVisible = false }
    reviewTask?.cancel()
    askForReview()
  }

  private func askForReview() {
    reviewTask = nil
    FairReviewPrompt.askIfDue(
      keptSongs: saves.count,
      isSheetPresented: isSheetPresented || isUnlockPresented
    )
  }
}

struct PlaylistSidebarContentUnavailableView: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openTabURL) private var openTabURL
  @Environment(\.fairMusicActions) private var fairMusicActions

  var body: some View {
    // Fair Music Browser v2: the one empty state (DESIGN 4.4): the instruction and its button,
    // then "How it works" as plain lines on the background so they don't read as tiles.
    VStack(alignment: .leading, spacing: 0) {
      Image(systemName: "music.note")
        .font(.system(size: 40, weight: .light))
        .foregroundStyle(Color(braveSystemName: .iconSecondary))
        .accessibilityHidden(true)
      Text(Strings.FairMusicUI.emptyTitle)
        .fairFont(.heading03)
        .foregroundStyle(Color(braveSystemName: .textPrimary))
        .padding(.top, 16)
      Text(Strings.FairMusicUI.emptyBody)
        .fairFont(.body02)
        .foregroundStyle(Color(braveSystemName: .textSecondary))
        .padding(.top, 8)
      Button {
        dismiss()
        fairMusicActions.onFindMusic?()
      } label: {
        HStack(spacing: 32) {
          Text(Strings.FairMusicUI.findMusic)
            .fairFont(.bodyCompact02)
          Image(systemName: "magnifyingglass")
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .foregroundStyle(Color.white)
        .background(Color(braveSystemName: .buttonBackground))
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .dynamicTypeSize(...DynamicTypeSize.accessibility2)
      .padding(.top, 24)
      if FairMusicSample.isLive {
        Button {
          openTabURL(FairMusicSample.url)
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "play.fill")
              .accessibilityHidden(true)
            Text(Strings.FairMusicUI.sampleSong)
          }
          .fairFont(.bodyCompact02)
          .foregroundStyle(Color(braveSystemName: .textInteractive))
          .frame(minHeight: 48)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
      }
      Text(Strings.FairMusicUI.howItWorks)
        .fairFont(.heading01)
        .foregroundStyle(Color(braveSystemName: .textPrimary))
        .accessibilityAddTraits(.isHeader)
        .padding(.top, 40)
      VStack(alignment: .leading, spacing: 12) {
        howStep(systemImage: "play.fill", text: Strings.FairMusicUI.howStep1)
        howStep(systemImage: "checkmark", text: Strings.FairMusicUI.howStep2)
        howStep(systemImage: "wifi.slash", text: Strings.FairMusicUI.howStep3)
      }
      .padding(.top, 16)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
  }

  private func howStep(systemImage: String, text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 16) {
      Image(systemName: systemImage)
        .font(.system(size: 18))
        .frame(width: 24)
        .accessibilityHidden(true)
      Text(text)
        .fairFont(.body01)
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(Color(braveSystemName: .textSecondary))
  }
}

#if DEBUG
#Preview {
  PlaylistSidebarList(
    folders: [],
    folderID: "",
    selectedItemID: .constant(nil),
    isPlaying: false,
    onPlaylistUpdated: {}
  )
}
#endif
