// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Data
import DesignSystem
import Foundation

/// Fair Music Browser: what is playing now, for everything that shows it: the mini players, the
/// library's playing row, Up next and Browse's Music button. One audio source at a time: a web page's song (published by
/// Browse while Music is open) or else the library's player. Opening Music never stops the page;
/// the library starting a song pauses the page (`libraryWillPlay`).
@MainActor public final class FairNowPlaying: ObservableObject {
  public static let shared = FairNowPlaying()

  /// A web page's song.
  public struct PageSong: Equatable {
    /// The song's name as the library names it ("Title – Artist", see `name(title:artist:)`), or
    /// the page's title.
    public var name: String
    /// The library's copy of the song, when it is kept.
    public var itemID: PlaylistItem.ID?
    /// The page, for the sleeve's artwork and the host shown when there is no artist.
    public var pageURL: URL?
    /// The media, for the sleeve's artwork.
    public var mediaURL: URL?
    /// Playing, or paused from Music's mini player.
    public var isPlaying: Bool

    public init(
      name: String,
      itemID: PlaylistItem.ID?,
      pageURL: URL?,
      mediaURL: URL?,
      isPlaying: Bool
    ) {
      self.name = name
      self.itemID = itemID
      self.pageURL = pageURL
      self.mediaURL = mediaURL
      self.isPlaying = isPlaying
    }

    /// The name the library gives a song a page credits as `title` by `artist` (the same rules
    /// as `PlaylistScript` when it keeps the song), so a song is named alike everywhere.
    public static func name(title: String, artist: String) -> String {
      let title = title.replacingOccurrences(
        of: #"\s*[-–] YouTube(?: Music)?$"#,
        with: "",
        options: [.regularExpression, .caseInsensitive]
      ).trimmingCharacters(in: .whitespaces)
      let artist = artist.replacingOccurrences(of: #" - Topic$"#, with: "", options: .regularExpression)
        .trimmingCharacters(in: .whitespaces)
      guard !artist.isEmpty else { return title }
      var song = title
      if title.hasPrefix(artist + " - ") {
        song = String(title.dropFirst(artist.count + 3))
      } else if title.hasSuffix(" - " + artist) {
        song = String(title.dropLast(artist.count + 3))
      }
      return song + FairTitle.separator + artist
    }
  }

  /// What plays now: the page's song, or the library's.
  public enum Current: Equatable {
    case page(PageSong)
    case library(PlaylistItem.ID, isPlaying: Bool)

    /// The library row of the song, if it is in the library.
    public var itemID: PlaylistItem.ID? {
      switch self {
      case .page(let song): song.itemID
      case .library(let id, _): id
      }
    }

    public var isPlaying: Bool {
      switch self {
      case .page(let song): song.isPlaying
      case .library(_, let isPlaying): isPlaying
      }
    }
  }

  /// The page's song while it plays (or was paused from Music); nil when the page plays nothing.
  /// Browse publishes it while Music is open or the page plays.
  @Published public private(set) var pageSong: PageSong?

  /// Set by Browse: pause or resume the page's song from Music's mini player.
  public var onTogglePlayback: (() -> Void)?
  /// Set by Browse: close Music and show the page.
  public var onShowPage: (() -> Void)?
  /// Set by Browse: the library is about to play, so the page pauses.
  public var onLibraryWillPlay: (() -> Void)?

  private init() {}

  /// What plays now: the page's song, else the library's song once it has played this session
  /// (Brave restores the last selected song without playing it).
  public func current(library: PlayerModel) -> Current? {
    if let pageSong { return .page(pageSong) }
    guard library.fairShowsMiniPlayer, let id = library.selectedItemID else { return nil }
    return .library(id, isPlaying: library.isPlaying)
  }

  public func update(_ song: PageSong?) {
    if pageSong != song { pageSong = song }
  }

  func togglePlayback() { onTogglePlayback?() }

  func showPage() { onShowPage?() }

  /// Called by `PlayerModel.play()`, which isn't isolated to the main actor.
  nonisolated static func libraryWillPlay() {
    Task { @MainActor in
      shared.onLibraryWillPlay?()
    }
  }
}
