// Copyright 2026 The Music Browser Authors. MPL-2.0.

import UIKit
import XCTest

@testable import PlaylistUI

// Fair Music Browser v3 "Sleeve": the mixes Music computes and the square artwork crop.
final class FairMusicShelfTests: XCTestCase {
  private typealias Mix = FairMix<Int>

  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
  }()

  /// 21 Dec 2026 12:00 UTC.
  private let now = Date(timeIntervalSince1970: 1_797_854_400)

  private func song(_ id: Int, _ title: String, daysAgo: Double, hour: Int) -> Mix.Song {
    let day = calendar.startOfDay(for: now.addingTimeInterval(-daysAgo * 24 * 60 * 60))
    return .init(id: id, rawTitle: title, dateAdded: day.addingTimeInterval(Double(hour) * 3600))
  }

  func testArtistMixesNeedThreeSongsAndTheBiggestComeFirst() {
    let songs = [
      song(1, "cold/mess – Prateek Kuhad", daysAgo: 10, hour: 12),
      song(2, "Gorillaz - Feel Good Inc. (Official Video)", daysAgo: 10, hour: 12),
      song(3, "Kasoor – Prateek Kuhad", daysAgo: 11, hour: 12),
      song(4, "Gorillaz - On Melancholy Hill", daysAgo: 11, hour: 12),
      song(5, "Tum Jab Paas – Prateek Kuhad", daysAgo: 12, hour: 12),
      song(6, "Gorillaz - Clint Eastwood", daysAgo: 12, hour: 12),
      song(7, "Sonne – Rammstein", daysAgo: 13, hour: 12),
      song(8, "Prateek Kuhad - Raat Raazi", daysAgo: 13, hour: 12),
    ]
    let mixes = Mix.mixes(from: songs, now: now, calendar: calendar)
    XCTAssertEqual(mixes.map(\.kind), [.artist("Prateek Kuhad"), .artist("Gorillaz")])
    XCTAssertEqual(mixes.first?.items, [1, 3, 5, 8])
    XCTAssertEqual(mixes.last?.items, [2, 4, 6])
  }

  func testTimeMixesUseTheDateAddedAndSkipTheWholeLibrary() {
    let songs = [
      song(1, "A", daysAgo: 1, hour: 23),
      song(2, "B", daysAgo: 2, hour: 2),
      song(3, "C", daysAgo: 3, hour: 22),
      song(4, "D", daysAgo: 4, hour: 12),
      song(5, "E", daysAgo: 30, hour: 12),
    ]
    let mixes = Mix.mixes(from: songs, now: now, calendar: calendar)
    XCTAssertEqual(mixes.map(\.kind), [.afterDark, .thisWeek])
    XCTAssertEqual(mixes.first?.items, [1, 2, 3])
    XCTAssertEqual(mixes.last?.items, [1, 2, 3, 4])

    // Everything kept this week is the library itself, not a mix.
    let thisWeekOnly = Mix.mixes(from: Array(songs.prefix(4)), now: now, calendar: calendar)
    XCTAssertTrue(thisWeekOnly.allSatisfy { $0.kind != .thisWeek })
  }

  func testLabelChannelsMakeNoArtistMix() {
    let songs = [
      song(1, "Kesariya | Brahmastra | Arijit Singh – T-Series", daysAgo: 10, hour: 12),
      song(2, "Kaise Hua | Kabir Singh | Vishal Mishra – T-Series", daysAgo: 10, hour: 12),
      song(3, "Tum Se Hi | Jab We Met | Mohit Chauhan – T-Series", daysAgo: 11, hour: 12),
      song(4, "Chan Chan – World Circuit Records", daysAgo: 11, hour: 12),
      song(5, "Amor Verdadero – World Circuit Records", daysAgo: 12, hour: 12),
      song(6, "El Cuarto de Tula – World Circuit Records", daysAgo: 12, hour: 12),
      song(7, "Sonne – Rammstein", daysAgo: 13, hour: 12),
      song(8, "Du Hast – Rammstein", daysAgo: 13, hour: 12),
      song(9, "Engel – Rammstein", daysAgo: 13, hour: 12),
    ]
    let mixes = Mix.mixes(from: songs, now: now, calendar: calendar)
    XCTAssertEqual(mixes.map(\.kind), [.artist("Rammstein")])
  }

  func testTooFewSongsMakeNoMixes() {
    let songs = [song(1, "A – X", daysAgo: 0, hour: 23), song(2, "B – X", daysAgo: 0, hour: 23)]
    XCTAssertTrue(Mix.mixes(from: songs, now: now, calendar: calendar).isEmpty)
  }

  private func image(width: Int, height: Int, content: CGRect) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
    return renderer.image { context in
      UIColor.black.setFill()
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
      UIColor(red: 0.3, green: 0.6, blue: 0.5, alpha: 1).setFill()
      context.fill(content)
    }
  }

  func testLetterboxedVideoFrameBecomesTheSquareInsideTheBars() {
    // A 480 × 360 thumbnail with a 16:9 picture between black bars (45 px each).
    let picture = CGRect(x: 0, y: 45, width: 480, height: 270)
    let letterboxed = image(width: 480, height: 360, content: picture)
    let square = FairArtwork.squared(letterboxed)
    let side = square.cgImage.map { ($0.width, $0.height) }
    XCTAssertEqual(side?.0, side?.1)
    // The square fits inside the picture: no bar rows survive.
    XCTAssertLessThanOrEqual(side?.1 ?? .max, 270)
    XCTAssertGreaterThanOrEqual(side?.1 ?? 0, 250)
  }

  func testDarkArtworkWithoutBarsStaysWhole() {
    let dark = image(width: 300, height: 300, content: .zero)
    let square = FairArtwork.squared(dark)
    XCTAssertEqual(square.cgImage?.width, 300)
    XCTAssertEqual(square.cgImage?.height, 300)
  }
}
