// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Data
import DesignSystem
import PlaylistUI
import SwiftUI

/// Fair Music Browser v3 "Sleeve": what Browse's Music button shows. `FairBrowseController`
/// feeds it: the last kept song, the keeping progress (a terracotta ring) and Music's player.
/// The record's label is what plays now (`FairNowPlaying`), else the last kept song, and the
/// record turns while it plays. "+N" comes from `FairModeStrings.unseenKeptCountKey`.
@MainActor final class FairMusicButtonModel: ObservableObject {
  static let shared = FairMusicButtonModel()

  struct Label: Equatable {
    var title: String
    var subtitle: String?
    var assetURL: URL?
    var pageURL: URL?
  }

  @Published private(set) var label: Label?
  /// 0...1 while a song from the page is being kept; `nil` otherwise.
  @Published var keepingProgress: Double?
  /// Music's player, once Music has been opened.
  @Published var playerModel: PlayerModel?

  private init() {
    refreshLabel()
  }

  func refreshLabel() {
    label = PlaylistItem.lastAdded().map(Label.init(item:))
  }
}

extension FairMusicButtonModel.Label {
  init(item: PlaylistItem) {
    let parts = FairTitle.split(item.name)
    self.init(
      title: parts.title,
      subtitle: parts.name,
      assetURL: URL(string: item.mediaSrc),
      pageURL: URL(string: item.pageSrc)
    )
  }

  /// What plays now, as Music's mini player shows it.
  init?(_ current: FairNowPlaying.Current?) {
    switch current {
    case .page(let song):
      let parts = FairTitle.split(song.name)
      self.init(
        title: parts.title,
        subtitle: parts.name,
        assetURL: song.mediaURL ?? song.pageURL,
        pageURL: song.pageURL
      )
    case .library(let id, _):
      guard let item = PlaylistItem.getItem(id: id) else { return nil }
      self.init(item: item)
    case nil:
      return nil
    }
  }
}

/// The Music button: a small record at the right of Browse's bar. Its label is what plays now or
/// else the song kept last, a ring fills while a song is kept, "+N" counts songs kept since Music
/// was last opened, and it turns while what it shows plays.
struct FairMusicButton: View {
  @ObservedObject var model: FairMusicButtonModel
  var onOpen: () -> Void

  @AppStorage(FairModeStrings.unseenKeptCountKey) private var unseenKeptCount = 0

  static let recordSide: CGFloat = 46

  var body: some View {
    Button(action: onOpen) {
      record
        .frame(width: Self.recordSide, height: Self.recordSide)
        .overlay {
          if let progress = model.keepingProgress {
            keepingRing(progress)
          }
        }
        .overlay(alignment: .topTrailing) {
          if unseenKeptCount > 0 {
            keptTag
          }
        }
        .frame(width: 56, height: 56)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .animation(.easeOut(duration: 0.2), value: unseenKeptCount)
    .animation(.easeOut(duration: 0.2), value: model.keepingProgress == nil)
    .accessibilityLabel(FairModeStrings.music)
    .accessibilityValue(unseenKeptCount > 0 ? FairModeStrings.keptBadge : "")
    .accessibilityIdentifier("FairMode.Music")
  }

  @ViewBuilder private var record: some View {
    if let playerModel = model.playerModel {
      PlayingRecord(playerModel: playerModel, lastKept: model.label)
    } else {
      PageRecord(lastKept: model.label)
    }
  }

  private func keepingRing(_ progress: Double) -> some View {
    ZStack {
      Circle().stroke(FairSleeveTheme.accent.opacity(0.18), lineWidth: 3)
      Circle()
        .trim(from: 0, to: max(0.02, min(1, progress)))
        .stroke(FairSleeveTheme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
        .rotationEffect(.degrees(-90))
    }
    .padding(-5)
    .accessibilityHidden(true)
  }

  private var keptTag: some View {
    Text(verbatim: "+\(min(unseenKeptCount, 99))")
      .font(.system(size: 11, weight: .bold))
      .monospacedDigit()
      .foregroundStyle(Color.white)
      .padding(.horizontal, 5)
      .frame(minWidth: 22, minHeight: 22)
      .background(Capsule().fill(FairSleeveTheme.accent))
      .overlay(Capsule().strokeBorder(FairSleeveTheme.paper, lineWidth: 2.5))
      .offset(x: 6, y: -6)
      .transition(.scale.combined(with: .opacity))
      .accessibilityHidden(true)
  }
}

/// The record while Music's player exists: what plays now, the page's song or Music's.
private struct PlayingRecord: View {
  @ObservedObject var playerModel: PlayerModel
  @ObservedObject private var nowPlaying = FairNowPlaying.shared
  var lastKept: FairMusicButtonModel.Label?

  var body: some View {
    let current = nowPlaying.current(library: playerModel)
    FairRecord(isSpinning: current?.isPlaying == true) {
      RecordLabel(label: FairMusicButtonModel.Label(current) ?? lastKept)
    }
  }
}

/// The record before Music has been opened: the page's song while it plays.
private struct PageRecord: View {
  @ObservedObject private var nowPlaying = FairNowPlaying.shared
  var lastKept: FairMusicButtonModel.Label?

  var body: some View {
    let song = nowPlaying.pageSong
    FairRecord(isSpinning: song?.isPlaying == true) {
      RecordLabel(label: FairMusicButtonModel.Label(song.map { .page($0) }) ?? lastKept)
    }
  }
}

/// The record's centre: the song's sleeve, or a terracotta label before any song.
private struct RecordLabel: View {
  var label: FairMusicButtonModel.Label?

  var body: some View {
    if let label {
      FairItemSleeve(
        title: label.title,
        subtitle: label.subtitle,
        assetURL: label.assetURL,
        pageURL: label.pageURL
      )
    } else {
      FairSleeveTheme.accent
    }
  }
}
