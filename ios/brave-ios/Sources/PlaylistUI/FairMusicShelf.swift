// Copyright 2026 The Music Browser Authors. MPL-2.0.

import CoreData
import Data
import DesignSystem
import Foundation
import Playlist
import Strings
import SwiftUI

// Fair Music Browser v3 "Sleeve": the Music library is a shelf. "Kept lately" covers stand on a
// wooden edge with their record peeking out, Mixes are computed from what was kept, and the
// user's own playlists show only when there are some. The song list follows (PlaylistContentView).

extension FairItemSleeve {
  init(item: PlaylistItem) {
    let parts = FairTitle.split(item.name)
    self.init(
      title: parts.title,
      subtitle: parts.name,
      assetURL: URL(string: item.mediaSrc),
      pageURL: URL(string: item.pageSrc)
    )
  }
}

/// A mix the library can compute from its own data: one artist (from the `FairTitle` split, not a
/// label's channel), songs kept after dark (9 pm to 5 am) and songs kept this week. Genre or "most
/// played" mixes would need data the app doesn't keep, so there are none.
struct FairMix<ID: Hashable>: Identifiable {
  enum Kind: Hashable {
    case artist(String)
    case afterDark
    case thisWeek
  }

  struct Song {
    var id: ID
    var rawTitle: String
    var dateAdded: Date
  }

  var kind: Kind
  /// Newest first, like the songs they were made from.
  var items: [ID]

  var id: Kind { kind }

  static var minimumSongs: Int { 3 }
  static var maximumArtistMixes: Int { 2 }

  /// `songs` newest first. A mix needs `minimumSongs`; a time mix that would hold the whole
  /// library says nothing new, so it is left out.
  static func mixes(from songs: [Song], now: Date, calendar: Calendar) -> [FairMix] {
    var artistNames: [String: String] = [:]
    var artistItems: [String: [ID]] = [:]
    var artistOrder: [String] = []
    var afterDark: [ID] = []
    var thisWeek: [ID] = []
    let weekAgo = now.addingTimeInterval(-7 * 24 * 60 * 60)
    for song in songs {
      if let name = FairTitle.split(song.rawTitle).name, !FairLabelChannel.contains(name) {
        let key = name.lowercased()
        if artistItems[key] == nil {
          artistNames[key] = name
          artistOrder.append(key)
        }
        artistItems[key, default: []].append(song.id)
      }
      let hour = calendar.component(.hour, from: song.dateAdded)
      if hour >= 21 || hour < 5 { afterDark.append(song.id) }
      if song.dateAdded > weekAgo { thisWeek.append(song.id) }
    }
    // Most songs first; for a tie, the artist kept most recently (`artistOrder` is newest first).
    let artists =
      artistOrder
      .enumerated()
      .filter { artistItems[$0.element, default: []].count >= minimumSongs }
      .sorted {
        let lhs = artistItems[$0.element, default: []].count
        let rhs = artistItems[$1.element, default: []].count
        return lhs != rhs ? lhs > rhs : $0.offset < $1.offset
      }
      .prefix(maximumArtistMixes)
      .map { artist in
        FairMix(
          kind: .artist(artistNames[artist.element] ?? artist.element),
          items: artistItems[artist.element] ?? []
        )
      }
    var mixes = Array(artists)
    for (kind, items) in [(Kind.afterDark, afterDark), (Kind.thisWeek, thisWeek)]
    where items.count >= minimumSongs && items.count < songs.count {
      mixes.append(FairMix(kind: kind, items: items))
    }
    return mixes
  }
}

/// Big label and show channels upload songs by many artists, so their name makes no artist mix.
enum FairLabelChannel {
  static let names: Set<String> = [
    "t-series", "zee music company", "sony music india", "saregama music", "tips official",
    "yrf", "speed records", "desi music factory", "eros now music", "shemaroo filmi gaane",
    "coke studio", "coke studio pakistan", "coke studio bharat", "mtv unplugged", "scoopwhoop",
    "hybe labels", "smtown", "1thek (원더케이)", "jyp entertainment", "nocopyrightsounds",
    "trap nation", "chill nation", "proximity", "majestic casual", "mrsuicidesheep",
  ]

  /// A known label or show, or a name that says it is one ("… Records", "… Labels",
  /// "… Music Company", "… Entertainment").
  static func contains(_ name: String) -> Bool {
    let key = name.lowercased()
    if names.contains(key) { return true }
    return [" records", " labels", " music company", " entertainment"].contains {
      key.hasSuffix($0)
    }
  }
}

extension FairMix.Kind {
  var title: String {
    switch self {
    case .artist(let name): return name
    case .afterDark: return Strings.FairMusicUI.keptAfterDark
    case .thisWeek: return Strings.FairMusicUI.thisWeek
    }
  }

  var tintIndex: Int {
    switch self {
    case .artist: return 0
    case .afterDark: return 1
    case .thisWeek: return 2
    }
  }
}

/// The shelf sections above the song list: Kept lately, Mixes and Playlists.
struct FairMusicShelf: View {
  @ObservedObject var playerModel: PlayerModel
  var folders: [PlaylistFolder]
  /// Scrolls to the song list ("See all", a playlist).
  var onShowSongs: () -> Void

  @FetchRequest(
    sortDescriptors: [.init(keyPath: \PlaylistItem.dateAdded, ascending: false)]
  ) private var newestItems: FetchedResults<PlaylistItem>

  @State private var mixes: [FairMix<PlaylistItem.ID>] = []

  static var keptLatelyCount: Int { 12 }

  private var keptLately: [PlaylistItem] {
    Array(newestItems.prefix(Self.keptLatelyCount))
  }

  private var playlists: [PlaylistFolder] {
    folders.filter { $0.uuid != PlaylistFolder.savedFolderUUID }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if !keptLately.isEmpty {
        keptLatelySection
      }
      if !mixes.isEmpty {
        mixesSection
          .padding(.top, 28)
      }
      if !playlists.isEmpty {
        playlistsSection
          .padding(.top, 28)
      }
    }
    .task(id: newestItems.count) {
      mixes = FairMix<PlaylistItem.ID>.mixes(
        from: newestItems.map {
          FairMix<PlaylistItem.ID>.Song(id: $0.id, rawTitle: $0.name, dateAdded: $0.dateAdded)
        },
        now: .now,
        calendar: .current
      )
    }
  }

  private func heading(_ title: String) -> some View {
    Text(title)
      .fairSerif(23, relativeTo: .title2)
      .foregroundStyle(FairSleeveTheme.ink)
      .accessibilityAddTraits(.isHeader)
  }

  // MARK: Kept lately

  private var keptLatelySection: some View {
    let coverSide: CGFloat = 146
    let ids = keptLately.map(\.id)
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline) {
        heading(Strings.FairMusicUI.keptLately)
        Spacer()
        Button(Strings.FairMusicUI.seeAll, action: onShowSongs)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(FairSleeveTheme.accent)
          .frame(minHeight: 44)
      }
      .padding(.horizontal, 20)
      ScrollView(.horizontal) {
        LazyHStack(alignment: .top, spacing: 26) {
          ForEach(keptLately) { item in
            let parts = FairTitle.split(item.name)
            Button {
              Task {
                await playerModel.playQueue(
                  ids,
                  startingAt: item.id,
                  title: Strings.FairMusicUI.keptLately,
                  shuffle: false
                )
              }
            } label: {
              VStack(alignment: .leading, spacing: 0) {
                coverOnRecord(item: item, side: coverSide)
                  .frame(width: coverSide, height: coverSide, alignment: .leading)
                // The shelf edge sits under the covers (drawn behind the row below).
                Color.clear.frame(height: 18)
                Text(parts.title)
                  .fairSerif(17)
                  .foregroundStyle(FairSleeveTheme.ink)
                  .lineLimit(1)
                Text(parts.name ?? " ")
                  .font(.footnote)
                  .foregroundStyle(FairSleeveTheme.inkSecondary)
                  .lineLimit(1)
                  .padding(.top, 1)
              }
              .frame(width: coverSide, alignment: .leading)
              .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
          }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
      }
      .scrollIndicators(.hidden)
      .background(alignment: .top) {
        // The shelf: a wooden edge right under the covers, across the screen; the covers slide
        // along it.
        VStack(spacing: 0) {
          FairSleeveTheme.shelf.frame(height: 9)
          Color.black.opacity(0.12).frame(height: 1)
        }
        .shadow(color: Color.black.opacity(0.22), radius: 5, y: 5)
        .padding(.top, 8 + coverSide)
      }
    }
  }

  /// A cover standing in front of its record, which peeks out on the right.
  private func coverOnRecord(item: PlaylistItem, side: CGFloat) -> some View {
    ZStack(alignment: .leading) {
      FairRecord(labelScale: 0.34) {
        FairItemSleeve(item: item)
      }
      .frame(width: side * 0.92, height: side * 0.92)
      .offset(x: side * 0.18)
      FairItemSleeve(item: item)
        .frame(width: side, height: side)
        .shadow(color: Color(red: 0.16, green: 0.09, blue: 0.03).opacity(0.45), radius: 8, y: 8)
    }
  }

  // MARK: Mixes

  private var mixesSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        heading(Strings.FairMusicUI.mixes)
        Spacer()
        Text(Strings.FairMusicUI.mixesNote)
          .font(.footnote)
          .foregroundStyle(FairSleeveTheme.inkSecondary)
      }
      .padding(.horizontal, 20)
      ScrollView(.horizontal) {
        HStack(spacing: 12) {
          ForEach(mixes) { mix in
            Button {
              Task {
                await playerModel.playQueue(mix.items, title: mix.kind.title, shuffle: false)
              }
            } label: {
              mixCard(mix)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 20)
      }
      .scrollIndicators(.hidden)
    }
  }

  private func mixCard(_ mix: FairMix<PlaylistItem.ID>) -> some View {
    let covers = mix.items.prefix(3).compactMap { PlaylistItem.getItem(id: $0) }
    return VStack(alignment: .leading, spacing: 0) {
      ZStack(alignment: .topLeading) {
        ForEach(Array(covers.enumerated()), id: \.element.id) { index, item in
          FairItemSleeve(item: item)
            .frame(width: 72, height: 72)
            .shadow(color: Color.black.opacity(0.35), radius: 6, y: 6)
            .rotationEffect(.degrees([-8, 0, 7][index]))
            .offset(x: 12 + CGFloat(index) * 30, y: [10, 2, 12][index])
        }
      }
      .frame(width: 144, height: 88, alignment: .topLeading)
      Text(mix.kind.title)
        .fairSerif(19)
        .foregroundStyle(FairSleeveTheme.ink)
        .lineLimit(1)
        .padding(.top, 10)
      Text(songCount(mix.items.count))
        .font(.footnote)
        .foregroundStyle(FairSleeveTheme.inkSecondary)
        .padding(.top, 2)
    }
    .padding(.horizontal, 14)
    .padding(.top, 14)
    .padding(.bottom, 12)
    .frame(width: 172, alignment: .leading)
    .background(FairSleeveTheme.mixTints[mix.kind.tintIndex], in: .rect(cornerRadius: 18))
    .accessibilityElement(children: .combine)
  }

  // MARK: Playlists

  private var playlistsSection: some View {
    VStack(alignment: .leading, spacing: 4) {
      heading(Strings.FairMusicUI.playlists)
      ForEach(playlists, id: \.objectID) { folder in
        let items = PlaylistItem.getItems(parentFolder: folder)
        Button {
          playerModel.selectedFolderID = folder.id
          onShowSongs()
        } label: {
          HStack(spacing: 14) {
            mosaic(items.prefix(4).map { $0 })
              .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 1) {
              Text(folder.title ?? "")
                .fairSerif(18)
                .foregroundStyle(FairSleeveTheme.ink)
              Text(songCount(items.count))
                .font(.footnote)
                .foregroundStyle(FairSleeveTheme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(FairSleeveTheme.inkSecondary)
              .accessibilityHidden(true)
          }
          .padding(.vertical, 10)
          .overlay(alignment: .bottom) {
            FairSleeveTheme.line.frame(height: 1)
          }
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
      }
    }
    .padding(.horizontal, 20)
  }

  private func mosaic(_ items: [PlaylistItem]) -> some View {
    let columns = [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)]
    return LazyVGrid(columns: columns, spacing: 0) {
      ForEach(0..<4, id: \.self) { index in
        if index < items.count {
          FairItemSleeve(item: items[index])
        } else {
          FairSleeveTheme.chip.aspectRatio(1, contentMode: .fit)
        }
      }
    }
    .clipShape(.rect(cornerRadius: 4))
  }

  private func songCount(_ count: Int) -> String {
    count == 1
      ? Strings.FairMusicUI.songsOne
      : String(format: Strings.FairMusicUI.songsOther, count.formatted())
  }
}
