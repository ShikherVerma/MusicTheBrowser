// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import XCTest

@testable import PlaylistUI

/// Fair Music Browser: each song of a page that changes songs in place shows its own picture.
final class MediaThumbnailLoaderTests: XCTestCase {
  /// A page address no other run has cached a picture for.
  private func newPage() throws -> URL {
    try XCTUnwrap(URL(string: "https://example.com/listen?track=\(UUID().uuidString)"))
  }

  private func songWithPicture() throws -> URL {
    try XCTUnwrap(
      Bundle.module.url(forResource: "Big_Buck_Bunny_360_10s_1MB", withExtension: "mp4")
    )
  }

  /// The next song's media isn't known yet, so its picture can't load.
  @MainActor func testASongWithoutAPictureDoesNotShowThePreviousSongs() async throws {
    let loader = MediaThumbnailLoader()
    try await loader.loadThumbnail(assetURL: try songWithPicture(), pageURL: try newPage())
    XCTAssertNotNil(loader.image)

    let nextPage = try newPage()
    try? await loader.loadThumbnail(assetURL: nextPage, pageURL: nextPage)
    XCTAssertNil(loader.image)
  }
}
