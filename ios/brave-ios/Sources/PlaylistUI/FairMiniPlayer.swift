// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Data
import DesignSystem
import Strings
import SwiftUI

/// Fair Music Browser v2: whether the library has played this session. The mini player stays
/// hidden until it has (DESIGN 4.3), even though Brave restores the last selected song.
@MainActor final class FairPlaybackSession: ObservableObject {
  static let shared = FairPlaybackSession()
  @Published private(set) var didPlay = false

  func notePlaying(_ isPlaying: Bool) {
    if isPlaying && !didPlay { didPlay = true }
  }
}

extension PlayerModel {
  /// Fair Music Browser v2: Browse shows the mini player above the address field while this is
  /// true and the page's own media isn't playing (DESIGN 3.2, map 6c).
  @MainActor public var fairShowsMiniPlayer: Bool {
    selectedItemID != nil && (isPlaying || FairPlaybackSession.shared.didPlay)
  }
}

/// Fair Music Browser v3 "Sleeve": the mini player, a floating card over the bottom of Music and
/// above the address field in Browse. A turning record with the song's sleeve as its label, the
/// title in serif, the artist, pause and next, and a terracotta line for the position. It draws
/// nothing while `fairShowsMiniPlayer` is false. A tap on its body calls `onOpen` (Now Playing).
public struct FairMiniPlayer: View {
  @ObservedObject var playerModel: PlayerModel
  private let inBrowse: Bool
  var onOpen: () -> Void

  @ObservedObject private var session = FairPlaybackSession.shared
  @State private var currentTime: TimeInterval = 0
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  public init(playerModel: PlayerModel, inBrowse: Bool = false, onOpen: @escaping () -> Void) {
    self.playerModel = playerModel
    self.inBrowse = inBrowse
    self.onOpen = onOpen
  }

  private var selectedItem: PlaylistItem? {
    playerModel.selectedItemID.flatMap { PlaylistItem.getItem(id: $0) }
  }

  public var body: some View {
    VStack(spacing: 0) {
      if playerModel.fairShowsMiniPlayer, !inBrowse || playerModel.isPlaying, let selectedItem {
        bar(for: selectedItem)
      }
    }
    .onChange(of: playerModel.isPlaying, initial: true) { _, isPlaying in
      session.notePlaying(isPlaying)
    }
  }

  private var progressFraction: CGFloat {
    guard let duration = playerModel.duration.seconds, duration > 0 else { return 0 }
    return CGFloat(min(1, max(0, currentTime / duration)))
  }

  /// The artist, or "Paused" when there is no artist and the song is paused.
  private func subtitle(name: String?) -> String? {
    if let name { return name }
    return playerModel.isPlaying ? nil : Strings.FairMusicUI.paused
  }

  private func bar(for item: PlaylistItem) -> some View {
    let parts = FairTitle.split(item.name)
    return HStack(spacing: 12) {
      Button(action: onOpen) {
        HStack(spacing: 12) {
          FairRecord(isSpinning: playerModel.isPlaying) {
            FairItemSleeve(
              title: parts.title,
              assetURL: URL(string: item.mediaSrc),
              pageURL: URL(string: item.pageSrc)
            )
          }
          .frame(width: 46, height: 46)
          VStack(alignment: .leading, spacing: 1) {
            Text(parts.title)
              .fairSerif(17)
              .foregroundStyle(FairSleeveTheme.ink)
              .lineLimit(1)
            if !dynamicTypeSize.isAccessibilitySize, let line = subtitle(name: parts.name) {
              Text(line)
                .font(.subheadline)
                .foregroundStyle(FairSleeveTheme.inkSecondary)
                .lineLimit(1)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      Button {
        playerModel.isPlaying.toggle()
      } label: {
        Label(
          playerModel.isPlaying
            ? Strings.Playlist.accessibilityPause : Strings.Playlist.accessibilityPlay,
          systemImage: playerModel.isPlaying ? "pause.fill" : "play.fill"
        )
        .labelStyle(.iconOnly)
        .font(.system(size: 22))
        .frame(width: 44, height: 48)
        .contentShape(.rect)
      }
      .accessibilityAddTraits(!playerModel.isPlaying ? .startsMediaSession : [])
      Button {
        Task { await playerModel.playNextItem() }
      } label: {
        Label(Strings.Playlist.accessibilityNextItem, systemImage: "forward.fill")
          .labelStyle(.iconOnly)
          .font(.system(size: 22))
          .frame(width: 44, height: 48)
          .contentShape(.rect)
      }
      .disabled(!playerModel.canPlayNextItem)
    }
    .buttonStyle(.plain)
    .foregroundStyle(FairSleeveTheme.ink)
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    .padding(.leading, 10)
    .padding(.trailing, 8)
    .frame(minHeight: 66)
    .background(FairSleeveTheme.raised)
    // The position: a terracotta line on the card's bottom edge, inset from the corners.
    .overlay(alignment: .bottom) {
      GeometryReader { proxy in
        ZStack(alignment: .leading) {
          Rectangle().fill(FairSleeveTheme.line)
          Rectangle()
            .fill(FairSleeveTheme.accent)
            .frame(width: proxy.size.width * progressFraction)
        }
      }
      .frame(height: 2)
      .padding(.horizontal, 18)
      .padding(.bottom, 1)
      .accessibilityHidden(true)
    }
    .clipShape(.rect(cornerRadius: 18))
    .overlay {
      RoundedRectangle(cornerRadius: 18).strokeBorder(FairSleeveTheme.line, lineWidth: 1)
    }
    .shadow(color: Color(red: 0.16, green: 0.09, blue: 0.03).opacity(0.22), radius: 14, y: 10)
    .padding(.horizontal, 10)
    .padding(.top, 6)
    .padding(.bottom, 8)
    .task(id: playerModel.isPlayerInForeground) {
      if !playerModel.isPlayerInForeground { return }
      currentTime = playerModel.currentTime
      for await time in playerModel.currentTimeStream {
        currentTime = time
      }
    }
  }
}
