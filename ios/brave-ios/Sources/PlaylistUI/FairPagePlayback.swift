// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation

/// Fair Music Browser: the song a web page plays while Music is open. Opening Music never stops
/// it, and Music's mini player shows it instead of the library's last song. Browse publishes the
/// song and performs the actions; Music only reads it. One audio source at a time: the library
/// starting a song pauses the page (`libraryWillPlay`).
@MainActor public final class FairPagePlayback: ObservableObject {
  public static let shared = FairPagePlayback()

  public struct Song: Equatable {
    /// The song's name as the page gives it ("Title – Artist", or a page title).
    public var name: String
    /// The artist when the page names one apart from the title.
    public var artist: String?
    /// The page, for the sleeve's artwork and the host shown when there is no artist.
    public var pageURL: URL?
    /// The media, for the sleeve's artwork.
    public var mediaURL: URL?
    /// Playing, or paused from Music's mini player.
    public var isPlaying: Bool

    public init(name: String, artist: String?, pageURL: URL?, mediaURL: URL?, isPlaying: Bool) {
      self.name = name
      self.artist = artist
      self.pageURL = pageURL
      self.mediaURL = mediaURL
      self.isPlaying = isPlaying
    }
  }

  /// The page's song while it plays (or was paused from Music); nil when the page plays nothing.
  @Published public private(set) var song: Song?

  /// Set by Browse: pause or resume the page's song from Music's mini player.
  public var onTogglePlayback: (() -> Void)?
  /// Set by Browse: close Music and show the page.
  public var onShowPage: (() -> Void)?
  /// Set by Browse: the library is about to play, so the page pauses.
  public var onLibraryWillPlay: (() -> Void)?

  private init() {}

  public func update(_ song: Song?) {
    if self.song != song { self.song = song }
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
