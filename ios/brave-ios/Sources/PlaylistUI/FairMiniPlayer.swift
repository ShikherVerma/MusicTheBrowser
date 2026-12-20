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

/// Fair Music Browser v2: the 64 pt mini player over the switch strip in Music and above the
/// address field in Browse (DESIGN 4.3). It draws nothing while `fairShowsMiniPlayer` is false.
/// A tap on its body calls `onOpen` (Now Playing).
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

  private func metaLine(name: String?) -> String {
    let state: String
    if !playerModel.isPlaying {
      state = Strings.FairMusicUI.paused
    } else if let duration = playerModel.duration.seconds {
      state =
        "\(Duration.seconds(currentTime).formatted(.timestamp)) / \(Duration.seconds(duration).formatted(.timestamp))"
    } else {
      state = Duration.seconds(currentTime).formatted(.timestamp)
    }
    guard let name else { return state }
    return String(format: Strings.FairMusicUI.rowMeta, name, state)
  }

  private func bar(for item: PlaylistItem) -> some View {
    let parts = FairTitle.split(item.name)
    return VStack(spacing: 0) {
      // Position line: neutral, not blue (DESIGN 3.1).
      GeometryReader { proxy in
        Rectangle()
          .fill(Color(braveSystemName: .textPrimary))
          .frame(width: proxy.size.width * progressFraction)
      }
      .frame(height: 2)
      .background(Color(braveSystemName: .dividerSubtle))
      .accessibilityHidden(true)
      HStack(spacing: 12) {
        Button(action: onOpen) {
          HStack(spacing: 12) {
            FairItemSleeve(
              title: parts.title,
              assetURL: URL(string: item.mediaSrc),
              pageURL: URL(string: item.pageSrc)
            )
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
              Text(parts.title)
                .fairFont(.bodyCompact02)
                .foregroundStyle(Color(braveSystemName: .textPrimary))
                .lineLimit(1)
              if !dynamicTypeSize.isAccessibilitySize {
                FairNumberText(metaLine(name: parts.name), token: .bodyCompact01)
                  .foregroundStyle(Color(braveSystemName: .textSecondary))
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
          .frame(width: 48, height: 48)
          .contentShape(.rect)
        }
        .accessibilityAddTraits(!playerModel.isPlaying ? .startsMediaSession : [])
        Button {
          Task { await playerModel.playNextItem() }
        } label: {
          Label(Strings.Playlist.accessibilityNextItem, systemImage: "forward.end.fill")
            .labelStyle(.iconOnly)
            .font(.system(size: 22))
            .frame(width: 48, height: 48)
            .contentShape(.rect)
        }
        .disabled(!playerModel.canPlayNextItem)
      }
      .buttonStyle(.plain)
      .foregroundStyle(Color(braveSystemName: .textPrimary))
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      .padding(.leading, 16)
      .padding(.trailing, 8)
      .frame(minHeight: 62)
    }
    .background(Color(braveSystemName: .containerBackground))
    .task(id: playerModel.isPlayerInForeground) {
      if !playerModel.isPlayerInForeground { return }
      currentTime = playerModel.currentTime
      for await time in playerModel.currentTimeStream {
        currentTime = time
      }
    }
  }
}
