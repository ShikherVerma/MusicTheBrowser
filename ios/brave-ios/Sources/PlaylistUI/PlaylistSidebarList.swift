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
  var selectedFolder: PlaylistFolder
  var onPlayAll: (Bool) -> Void

  // Music Browser: show the lifetime count only near the free limit.
  @ObservedObject private var saves = FairSaveCount.shared
  @ObservedObject private var unlock = FairUnlock.shared
  @ObservedObject private var status = FairLibraryStatus.shared
  @State private var isUnlockPresented = false
  @State private var isFirstSongNoticeVisible = false

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  @FetchRequest private var selectedFolderItems: FetchedResults<PlaylistItem>

  init(selectedFolder: PlaylistFolder, onPlayAll: @escaping (Bool) -> Void) {
    self.selectedFolder = selectedFolder
    self.onPlayAll = onPlayAll
    self._selectedFolderItems = .init(
      sortDescriptors: [],
      predicate: .init(format: "playlistFolder.uuid == %@", selectedFolder.id)
    )
  }

  /// From 900 songs until the unlock, the summary says how many free songs are left.
  private var isNearLimit: Bool {
    !unlock.isUnlocked && saves.count >= saves.limit * 9 / 10
  }

  private var hasKeptSong: Bool {
    selectedFolderItems.contains { status.keepState(for: $0) == .kept }
  }

  private var needInternetCount: Int {
    selectedFolderItems.filter {
      switch status.keepState(for: $0) {
      case .notKept, .failed: return true
      case .kept, .keeping: return false
      }
    }.count
  }

  /// Fair Music Browser v3: "392 songs, every one plays offline" when every song is kept on the
  /// phone; otherwise the count and how many need internet.
  private var summary: String {
    let count = selectedFolderItems.count
    let isAllKept = selectedFolderItems.allSatisfy { status.keepState(for: $0) == .kept }
    var parts: [String] = []
    if isAllKept {
      parts.append(
        count == 1
          ? Strings.FairMusicUI.playsOfflineOne
          : String(format: Strings.FairMusicUI.playsOfflineOther, count.formatted())
      )
    } else {
      parts.append(
        count == 1
          ? Strings.FairMusicUI.songsOne
          : String(format: Strings.FairMusicUI.songsOther, count.formatted())
      )
      if needInternetCount > 0 {
        parts.append(
          String(format: Strings.FairMusicUI.needInternet, needInternetCount.formatted())
        )
      }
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
    // Fair Music Browser v3 "Sleeve": "Music" in serif with Shuffle and Play beside it, one
    // summary line, and the notices only when they say something.
    VStack(alignment: .leading, spacing: 0) {
      let titleLayout =
        dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
      titleLayout {
        Text(Strings.FairMusicUI.musicTitle)
          .fairSerif(44, relativeTo: .largeTitle)
          .foregroundStyle(FairSleeveTheme.ink)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
          .frame(maxWidth: .infinity, alignment: .leading)
        if !isEmptyLibrary && selectedFolderItems.count > 1 {
          HStack(spacing: 8) {
            pill(Strings.FairMusicUI.shuffle, systemImage: "shuffle", isFilled: false) {
              onPlayAll(true)
            }
            pill(Strings.FairMusicUI.playAll, systemImage: "play.fill", isFilled: true) {
              onPlayAll(false)
            }
          }
          // The pills keep their words; "Music" shrinks first.
          .fixedSize()
          .padding(.bottom, 4)
        }
      }
      if !isEmptyLibrary {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          FairNumberText(summary, token: .bodyCompact01)
            .foregroundStyle(FairSleeveTheme.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
          if isNearLimit {
            Button(Strings.FairMusicUI.unlock) { isUnlockPresented = true }
              .fairFont(.bodyCompact02)
              .foregroundStyle(FairSleeveTheme.accent)
              .frame(minHeight: 44)
          }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, 6)
        statusLine
          .padding(.top, 4)
      }
      if isFirstSongNoticeVisible {
        FairInlineNotification(
          kind: .success,
          systemImage: "checkmark.circle.fill",
          title: Strings.FairMusicUI.firstSongTitle,
          message: Strings.FairMusicUI.firstSongBody,
          onClose: closeFirstSongNotice
        )
        .padding(.top, 16)
      }
      if unlock.didUnlock {
        FairInlineNotification(
          kind: .success,
          systemImage: "checkmark.circle.fill",
          message: Strings.FairMusicUI.unlocked,
          onClose: { unlock.clearUnlockNotice() }
        )
        .padding(.top, 16)
      }
      if !isEmptyLibrary && status.isOffline {
        FairInlineNotification(
          kind: .neutral,
          systemImage: "wifi.slash",
          message: Strings.FairMusicUI.offline
        )
        .padding(.top, 12)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 20)
    .padding(.top, 4)
    .padding(.bottom, 20)
    .sheet(isPresented: $isUnlockPresented) { FairUnlockView() }
    .onAppear {
      evaluateFirstSongMoment()
    }
    .onChange(of: hasKeptSong) { _, _ in
      evaluateFirstSongMoment()
    }
    .onDisappear {
      unlock.clearUnlockNotice()
    }
  }

  /// Shuffle (outlined) and Play (filled in ink), the library's two pills.
  private func pill(
    _ title: String,
    systemImage: String,
    isFilled: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Label(title, systemImage: systemImage)
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .foregroundStyle(isFilled ? FairSleeveTheme.paper : FairSleeveTheme.ink)
        .background {
          if isFilled {
            Capsule().fill(FairSleeveTheme.ink)
          } else {
            Capsule().strokeBorder(FairSleeveTheme.ink, lineWidth: 1.5)
          }
        }
        .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  /// Songs still being kept that aren't on screen (the summary says the rest).
  @ViewBuilder private var statusLine: some View {
    if status.offscreenKeepingCount > 0 {
      HStack(spacing: 8) {
        ProgressView()
          .progressViewStyle(.circular)
          .controlSize(.mini)
          .tint(FairSleeveTheme.inkSecondary)
        FairNumberText(
          String(
            format: Strings.FairMusicUI.stillKeeping,
            status.offscreenKeepingCount.formatted()
          ),
          token: .bodyCompact01
        )
      }
      .foregroundStyle(FairSleeveTheme.inkSecondary)
    }
  }

  /// Fair Music Browser v2: the first kept song gets "Your first song is kept" once. The rating
  /// ask never interrupts it: it waits for a kept song to end in Browse
  /// (`FairReviewPrompt.askAfterPageSongEnded`).
  private func evaluateFirstSongMoment() {
    guard hasKeptSong else { return }
    if !Preferences.FairMusicUI.didShowFirstSongNotice.value {
      Preferences.FairMusicUI.didShowFirstSongNotice.value = true
      if saves.count <= 3 {
        withAnimation(.snappy) { isFirstSongNoticeVisible = true }
      }
    }
  }

  private func closeFirstSongNotice() {
    withAnimation(.snappy) { isFirstSongNoticeVisible = false }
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
      FairSleeve(title: Strings.FairMusicUI.musicTitle)
        .frame(width: 104, height: 104)
      Text(Strings.FairMusicUI.emptyTitle)
        .fairSerif(28, relativeTo: .title)
        .foregroundStyle(FairSleeveTheme.ink)
        .padding(.top, 16)
      Text(Strings.FairMusicUI.emptyBody)
        .fairFont(.body02)
        .foregroundStyle(FairSleeveTheme.inkSecondary)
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
        .foregroundStyle(FairSleeveTheme.paper)
        .background(FairSleeveTheme.ink, in: .capsule)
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
          .foregroundStyle(FairSleeveTheme.accent)
          .frame(minHeight: 48)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
      }
      Text(Strings.FairMusicUI.howItWorks)
        .fairFont(.heading01)
        .foregroundStyle(FairSleeveTheme.ink)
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
    .foregroundStyle(FairSleeveTheme.inkSecondary)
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
