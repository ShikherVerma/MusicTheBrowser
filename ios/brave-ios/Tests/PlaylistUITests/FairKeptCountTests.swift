// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import TestHelpers
import XCTest

@testable import Data

/// Fair Music Browser: the free limit counts the songs whose copy is on the phone now.
final class FairKeptCountTests: CoreDataTestCase {
  private func info(_ i: Int) -> PlaylistInfo {
    .init(
      name: "Song \(i)",
      src: "https://example.com/\(i).mp3",
      pageSrc: "https://example.com/\(i)",
      pageTitle: "Song \(i)",
      mimeType: "audio",
      duration: 180,
      lastPlayedOffset: 0,
      detected: true,
      dateAdded: .now,
      tagId: UUID().uuidString,
      order: Int32(i),
      isInvisible: false
    )
  }

  private func add(_ infos: [PlaylistInfo], cachedData: Foundation.Data?) async {
    await withCheckedContinuation { continuation in
      PlaylistItem.addItems(infos, folderUUID: nil, cachedData: cachedData) {
        continuation.resume()
      }
    }
  }

  @MainActor func testOnlySongsWithACopyCount() async throws {
    XCTAssertEqual(PlaylistItem.keptCount(), 0)
    await add([info(0), info(1)], cachedData: Foundation.Data([1, 2, 3]))
    await add([info(2)], cachedData: nil)
    XCTAssertEqual(PlaylistItem.count(), 3)
    XCTAssertEqual(PlaylistItem.keptCount(), 2)
  }
}
