// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import XCTest

@testable import PlaylistUI

/// Fair Music Browser: a page's song is named as the library names it (fair-qa round 2, F13).
final class FairNowPlayingTests: XCTestCase {
  private func shown(title: String, artist: String) -> (title: String, name: String?) {
    FairTitle.split(FairNowPlaying.PageSong.name(title: title, artist: artist))
  }

  func testAChannelCreditIsTheArtist() {
    let parts = shown(title: "Lovely Day", artist: "BillWithersVEVO")
    XCTAssertEqual(parts.title, "Lovely Day")
    XCTAssertEqual(parts.name, "Bill Withers")
  }

  func testATitleThatNamesTheArtistKeepsTheLibrarysSplit() {
    // As kept: "Queen – Bohemian Rhapsody" by "Queen".
    let parts = shown(title: "Queen – Bohemian Rhapsody", artist: "Queen Official")
    XCTAssertEqual(parts.title, "Queen – Bohemian Rhapsody")
    XCTAssertEqual(parts.name, "Queen")
  }

  func testTheSameNameAsTheKeptSong() {
    // PlaylistScript keeps "Hello – Adele" for a page crediting "Adele - Hello" to "Adele".
    XCTAssertEqual(FairNowPlaying.PageSong.name(title: "Adele - Hello", artist: "Adele"), "Hello – Adele")
    XCTAssertEqual(
      FairNowPlaying.PageSong.name(title: "Creep - YouTube", artist: "Radiohead - Topic"),
      "Creep – Radiohead"
    )
    XCTAssertEqual(FairNowPlaying.PageSong.name(title: "Carefree", artist: ""), "Carefree")
  }
}
