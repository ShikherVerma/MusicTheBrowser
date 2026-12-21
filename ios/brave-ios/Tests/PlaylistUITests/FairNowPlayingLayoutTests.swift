// Copyright 2026 The Music Browser Authors. MPL-2.0.

import XCTest

@testable import PlaylistUI

// Fair Music Browser v3 "Sleeve": Now Playing's cover is centred and its record stays on screen
// at every iPhone width; Up next gives up rows before the cover shrinks.
final class FairNowPlayingLayoutTests: XCTestCase {
  /// Everything under the cover except Up next's rows, at the default text size.
  private let fixedHeight: CGFloat = 330
  private let rowHeight: CGFloat = 52

  private func layout(
    width: CGFloat,
    height: CGFloat,
    songsUpNext: Int = 3
  ) -> FairNowPlayingLayout {
    // Converge as SwiftUI does: lay out, measure, lay out again.
    var rows = FairUpNextRowsGeometry(height: 0, count: 0)
    var layout = FairNowPlayingLayout(
      size: CGSize(width: width, height: height),
      controlsHeight: 0,
      upNextRowsGeometry: rows,
      availableRows: songsUpNext
    )
    for _ in 0..<3 {
      rows = FairUpNextRowsGeometry(
        height: CGFloat(layout.upNextRows) * rowHeight,
        count: layout.upNextRows
      )
      layout = FairNowPlayingLayout(
        size: CGSize(width: width, height: height),
        controlsHeight: fixedHeight + rows.height,
        upNextRowsGeometry: rows,
        availableRows: songsUpNext
      )
    }
    return layout
  }

  private func assertRecordOnScreen(_ layout: FairNowPlayingLayout, width: CGFloat) {
    let coverLeading = (width - layout.coverSide) / 2
    let recordTrailing =
      coverLeading + layout.recordOffset + layout.coverSide * FairNowPlayingLayout.recordScale
    XCTAssertLessThanOrEqual(recordTrailing, width - FairNowPlayingLayout.recordEdgeInset + 0.001)
    XCTAssertGreaterThan(recordTrailing, coverLeading + layout.coverSide, "the record peeks out")
  }

  func testCoverFillsItsWidthAndUpNextTakesTheRest() {
    // 393 x 852 pt phone: Now Playing is about 715 pt tall under its top bar.
    let phone = layout(width: 393, height: 715)
    XCTAssertEqual(phone.coverSide, (393 - 48) * 0.87, accuracy: 0.001)
    XCTAssertEqual(phone.upNextRows, 1)
    assertRecordOnScreen(phone, width: 393)
    // 440 x 956 pt phone: room for two rows beside the full cover.
    let large = layout(width: 440, height: 819)
    XCTAssertEqual(large.coverSide, (440 - 48) * 0.87, accuracy: 0.001)
    XCTAssertEqual(large.upNextRows, 2)
    assertRecordOnScreen(large, width: 440)
  }

  func testShortScreenShrinksTheCoverAndKeepsOneRow() {
    // 375 x 667 pt phone: the cover shrinks to fit one Up next row.
    let small = layout(width: 375, height: 600)
    XCTAssertEqual(small.upNextRows, 1)
    XCTAssertEqual(small.coverSide, 600 - 12 - 330 - 52 - 4, accuracy: 0.001)
    assertRecordOnScreen(small, width: 375)
    // With no room at all the cover stops at its minimum and the page scrolls.
    XCTAssertEqual(layout(width: 375, height: 400).coverSide, FairNowPlayingLayout.minimumCoverSide)
  }

  func testRowsNeverExceedTheQueue() {
    XCTAssertEqual(layout(width: 440, height: 2000, songsUpNext: 2).upNextRows, 2)
    XCTAssertEqual(layout(width: 440, height: 2000, songsUpNext: 0).upNextRows, 0)
    XCTAssertEqual(layout(width: 440, height: 2000, songsUpNext: 9).upNextRows, 3)
  }
}
