// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Playlist
import XCTest

/// Fair Music Browser: a downloaded file is kept as the song only if it can be that song.
final class FairKeptCopyTests: XCTestCase {
  func testASilentPreviewClipIsNotTheSong() {
    // Google's 5.3 s video-only preview for a 3:02 song (QA round 1, B1).
    XCTAssertFalse(FairKeptCopy.isTheSong(declaredDuration: 182, copyDuration: 5.3, hasAudio: false))
    XCTAssertFalse(FairKeptCopy.isTheSong(declaredDuration: 182, copyDuration: 5.3, hasAudio: true))
  }

  func testAFileWithoutSoundIsNeverASong() {
    XCTAssertFalse(FairKeptCopy.isTheSong(declaredDuration: 182, copyDuration: 182, hasAudio: false))
  }

  func testTheWholeSongIsKept() {
    XCTAssertTrue(FairKeptCopy.isTheSong(declaredDuration: 182, copyDuration: 181.9, hasAudio: true))
    // A page that reported an ad's length before the song.
    XCTAssertTrue(FairKeptCopy.isTheSong(declaredDuration: 12, copyDuration: 182, hasAudio: true))
  }

  func testUnknownOrShortDeclaredLengthsDecideNothing() {
    XCTAssertTrue(FairKeptCopy.isTheSong(declaredDuration: 0, copyDuration: 5, hasAudio: true))
    XCTAssertTrue(FairKeptCopy.isTheSong(declaredDuration: 20, copyDuration: 5, hasAudio: true))
    XCTAssertTrue(
      FairKeptCopy.isTheSong(declaredDuration: .greatestFiniteMagnitude, copyDuration: 5, hasAudio: true)
    )
    XCTAssertTrue(FairKeptCopy.isTheSong(declaredDuration: 182, copyDuration: .nan, hasAudio: true))
  }
}
