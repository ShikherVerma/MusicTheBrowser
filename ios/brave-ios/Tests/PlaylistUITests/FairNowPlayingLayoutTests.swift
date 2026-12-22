// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SwiftUI
import XCTest

@testable import PlaylistUI

// Fair Music Browser v3 "Sleeve": Now Playing's cover is centred, its record stays on screen at
// every iPhone width, and its size depends on the screen and the text size only. The layout
// takes no song, queue or measurement, so a one- or two-line title, the last song, a one-song
// queue, a song without artwork and the first frame (nothing measured yet) all get the same
// cover and the same transport position.
final class FairNowPlayingLayoutTests: XCTestCase {
  private let metrics = FairNowPlayingMetrics(dynamicTypeSize: .large)

  /// Now Playing's height below its top bar: the screen less the status bar, the 44 pt bar and
  /// the home indicator.
  private func layout(width: CGFloat, height: CGFloat) -> FairNowPlayingLayout {
    FairNowPlayingLayout(size: CGSize(width: width, height: height), metrics: metrics)
  }

  private func assertRecordOnScreen(_ layout: FairNowPlayingLayout, width: CGFloat) {
    let coverLeading = (width - layout.coverSide) / 2
    let recordTrailing =
      coverLeading + layout.recordOffset + layout.coverSide * FairNowPlayingLayout.recordScale
    XCTAssertLessThanOrEqual(recordTrailing, width - FairNowPlayingLayout.recordEdgeInset + 0.001)
    XCTAssertGreaterThan(recordTrailing, coverLeading + layout.coverSide, "the record peeks out")
  }

  private func assertFits(_ layout: FairNowPlayingLayout, height: CGFloat) {
    let total =
      FairNowPlayingLayout.coverTopPadding + layout.coverSide + metrics.heightWithoutRows
      + CGFloat(layout.upNextRows) * metrics.upNextRow
    XCTAssertLessThanOrEqual(total, height, "no scrolling at the default text size")
  }

  func testTitleBlockHoldsTwoTitleLinesAndTheArtist() {
    let traits = UITraitCollection(preferredContentSizeCategory: .large)
    let title = FairNowPlayingMetrics.serifLineHeight(32, .largeTitle, traits)
    let artist = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).lineHeight
    XCTAssertGreaterThanOrEqual(metrics.titleBlock, 2 * title + artist)
  }

  func testOwnersPhoneKeepsAboutThreeHundredPoints() {
    // 393 x 852 pt: 852 - 59 - 44 - 34.
    let phone = layout(width: 393, height: 715)
    XCTAssertGreaterThanOrEqual(phone.coverSide, 290)
    XCTAssertLessThanOrEqual(phone.coverSide, (393 - 48) * 0.87 + 0.001)
    XCTAssertEqual(phone.upNextRows, 1)
    assertRecordOnScreen(phone, width: 393)
    assertFits(phone, height: 715)
  }

  func testLargeAndSmallPhones() {
    // 440 x 956 pt: 956 - 62 - 44 - 34.
    let large = layout(width: 440, height: 816)
    XCTAssertEqual(large.coverSide, (440 - 48) * 0.87, accuracy: 0.001)
    assertRecordOnScreen(large, width: 440)
    assertFits(large, height: 816)
    // 375 x 667 pt iPhone SE: 667 - 20 - 44.
    let small = layout(width: 375, height: 603)
    XCTAssertEqual(small.upNextRows, 1)
    XCTAssertGreaterThan(small.coverSide, FairNowPlayingLayout.minimumCoverSide)
    assertRecordOnScreen(small, width: 375)
    assertFits(small, height: 603)
  }

  func testSameInputsSameLayout() {
    // What a song change can't alter: the same container and text size give the same layout.
    XCTAssertEqual(layout(width: 393, height: 715), layout(width: 393, height: 715))
    XCTAssertEqual(
      FairNowPlayingMetrics(dynamicTypeSize: .large),
      FairNowPlayingMetrics(dynamicTypeSize: .large)
    )
  }

  func testLargerTextShrinksTheCoverNotTheTitleBlock() {
    let ax = FairNowPlayingMetrics(dynamicTypeSize: .accessibility3)
    XCTAssertGreaterThan(ax.titleBlock, metrics.titleBlock)
    let axLayout = FairNowPlayingLayout(size: CGSize(width: 393, height: 715), metrics: ax)
    XCTAssertLessThan(axLayout.coverSide, layout(width: 393, height: 715).coverSide)
    XCTAssertGreaterThanOrEqual(axLayout.coverSide, FairNowPlayingLayout.minimumCoverSide)
    XCTAssertEqual(layout(width: 375, height: 300).coverSide, FairNowPlayingLayout.minimumCoverSide)
  }
}
