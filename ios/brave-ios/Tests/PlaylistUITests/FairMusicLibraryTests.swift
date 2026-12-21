// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import XCTest

@testable import PlaylistUI

// Fair Music Browser v2: display helpers for the library, Now Playing and the unlock sheet.
final class FairMusicLibraryTests: XCTestCase {
  func testTitleSplitsAtTheLastEnDash() {
    let parts = FairTitle.split("Clair de lune – Debussy")
    XCTAssertEqual(parts.title, "Clair de lune")
    XCTAssertEqual(parts.name, "Debussy")

    let nested = FairTitle.split("Suite – Prelude – Bach")
    XCTAssertEqual(nested.title, "Suite – Prelude")
    XCTAssertEqual(nested.name, "Bach")
  }

  func testVideoSiteTitlesPutTheArtistInTheNameLine() {
    let parts = FairTitle.split(
      "Rick Astley - Never Gonna Give You Up (Official Video) (4K Remaster)"
    )
    XCTAssertEqual(parts.title, "Never Gonna Give You Up")
    XCTAssertEqual(parts.name, "Rick Astley")
    XCTAssertEqual(FairTitle.split("Carefree (Lyrics)").title, "Carefree")
    XCTAssertNil(FairTitle.split("Carefree (Lyrics)").name)
    XCTAssertEqual(FairTitle.split("A - B - C").name, nil)
  }

  func testPublishedCreditPrecedesTitleHeuristics() {
    let parts = FairTitle.split("First movement - Largo (Official Audio) – The Orchestra")
    XCTAssertEqual(parts.title, "First movement - Largo")
    XCTAssertEqual(parts.name, "The Orchestra")
    let legacy = FairTitle.split("A song (Lyric Video) - Artist | Producer")
    XCTAssertEqual(legacy.title, "A song")
    XCTAssertEqual(legacy.name, "Artist | Producer")
  }

  func testUploadClutterIsDroppedForDisplay() {
    let tags = FairTitle.split("Paresh Pahuja _Dooron_Dooron #trending #viral #song – Rishu Music .")
    XCTAssertEqual(tags.title, "Paresh Pahuja Dooron Dooron")
    XCTAssertEqual(tags.name, "Rishu Music")
    let bars = FairTitle.split("Kaafi Hai Na (Full Video) | Musafir Cafe | Singer – Label")
    XCTAssertEqual(bars.title, "Kaafi Hai Na")
    XCTAssertEqual(FairTitle.split("Dooron Dooron ❤️ | Paresh Pahuja (Live)").title, "Dooron Dooron")
    XCTAssertEqual(FairTitle.split("'Butter' Official MV – Label").title, "'Butter'")
    XCTAssertEqual(FairTitle.split("Numb (Official Music Video) [4K UPGRADE] – Linkin Park – Linkin Park").title, "Numb")
    let vevo = FairTitle.split("Bob Marley & The Wailers - Three Little Birds (Official Music Video) – BobMarleyVEVO")
    XCTAssertEqual(vevo.title, "Three Little Birds")
    XCTAssertEqual(vevo.name, "Bob Marley & The Wailers")
    let same = FairTitle.split("Rammstein - Du Hast (Official 4K Video) – Rammstein Official")
    XCTAssertEqual(same.title, "Du Hast")
    XCTAssertEqual(same.name, "Rammstein")
    let band = FairTitle.split("Poets of the Fall - Carnival of Rust (Official Video w/ Lyrics) – Poets of the Fall (Official)")
    XCTAssertEqual(band.title, "Carnival of Rust")
    XCTAssertEqual(band.name, "Poets of the Fall")
    // Song names that look like notes stay.
    XCTAssertEqual(FairTitle.split("Video – India.Arie").title, "Video")
    XCTAssertEqual(FairTitle.split("Song #1").title, "Song #1")
    XCTAssertEqual(FairTitle.split("Dance (Live at The O2) – Rick Astley").title, "Dance (Live at The O2)")
  }

  func testTitleWithoutASplitHasNoName() {
    for raw in ["Gymnopédie No. 1", "Op. 28 - No. 4", "– Chopin", "Nocturne – ", ""] {
      let parts = FairTitle.split(raw)
      XCTAssertNil(parts.name, raw)
      XCTAssertEqual(parts.title, raw.trimmingCharacters(in: .whitespacesAndNewlines), raw)
    }
  }

  func testSleevePaletteIsStableAndInRange() {
    let index = FairSleeve.paletteIndex(for: "Gymnopédie No. 1")
    XCTAssertEqual(index, FairSleeve.paletteIndex(for: "Gymnopédie No. 1"))
    for title in ["", "A", "Nocturne", "ショパン", "نوكتورن"] {
      XCTAssertTrue((0..<FairSleeve.paletteCount).contains(FairSleeve.paletteIndex(for: title)))
    }
  }

  func testSleeveMarkIsTheFirstLetterOrDigit() {
    XCTAssertEqual(FairSleeve.mark(for: "gnossienne"), "G")
    XCTAssertEqual(FairSleeve.mark(for: "“24” Preludes"), "2")
    XCTAssertNil(FairSleeve.mark(for: "♪ – …"))
  }

  func testNumbersAreMonoRunsAndWordsAreNot() {
    let runs = FairNumberText.runs(in: "1,000 songs · 14 h 2 min · 52 free left")
    XCTAssertEqual(runs.filter(\.isNumber).map(\.text), ["1,000", "14", "2", "52"])
    XCTAssertEqual(runs.map(\.text).joined(), "1,000 songs · 14 h 2 min · 52 free left")

    XCTAssertEqual(
      FairNumberText.runs(in: "Chopin · 0:41 / −1:30").filter(\.isNumber).map(\.text),
      ["0:41", "−1:30"]
    )
    XCTAssertEqual(
      FairNumberText.runs(in: "Keeping… 64%").filter(\.isNumber).map(\.text),
      ["64%"]
    )
    XCTAssertEqual(FairNumberText.runs(in: "Op. 28").filter(\.isNumber).map(\.text), ["28"])
  }
}
