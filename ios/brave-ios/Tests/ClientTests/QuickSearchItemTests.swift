// Copyright (c) 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import Preferences
import Strings
import SwiftUI
import UIKit
import XCTest

@testable import Brave

class QuickSearchItemTests: XCTestCase {

  override func setUp() {
    super.setUp()

    Preferences.Search.defaultEngineName.reset()
    Preferences.Search.defaultPrivateEngineName.reset()
    Preferences.Search.disabledEngines.reset()
    Preferences.Search.orderedEngines.reset()
    Preferences.Search.quickSearchOrder.reset()
    Preferences.Search.quickSearchDisabled.reset()
  }

  // MARK: - Helpers

  private func makeEngine(
    engineID: String?,
    shortName: String,
    searchTemplate: String = "https://example.com/?q={searchTerms}",
    isCustomEngine: Bool = false
  ) -> OpenSearchEngine {
    OpenSearchEngine(
      engineID: engineID,
      shortName: shortName,
      image: UIImage(),
      searchTemplate: searchTemplate,
      suggestTemplate: nil,
      isCustomEngine: isCustomEngine
    )
  }

  private func makeDataSource(
    engines: [OpenSearchEngine],
    defaultEngineName: String? = nil,
    storedOrder: [QuickSearchItemID]? = nil,
    disabledIDs: [QuickSearchItemID] = [],
    isPrivate: Bool = false
  ) -> SearchSuggestionDataSource {
    if let storedOrder {
      Preferences.Search.quickSearchOrder.value = storedOrder.map(\.rawValue)
    }
    if !disabledIDs.isEmpty {
      Preferences.Search.quickSearchDisabled.value = disabledIDs.map(\.rawValue)
    }
    let searchEngines = SearchEngines()
    searchEngines.orderedEngines = engines
    if let defaultEngineName {
      let type: DefaultEngineType = isPrivate ? .privateMode : .standard
      type.option.value = defaultEngineName
    }
    return SearchSuggestionDataSource(
      isPrivate: isPrivate,
      isAIChatAvailable: false,
      isPlaylistAvailable: false,
      searchEngines: searchEngines
    )
  }

  // MARK: - QuickSearchItem

  func testItemIDMatchesSource() {
    let engine = makeEngine(engineID: "google.com", shortName: "Google")
    XCTAssertEqual(QuickSearchItem(source: .engine(engine)).id, .engine("google.com"))

    let custom = makeEngine(
      engineID: nil,
      shortName: "Custom",
      searchTemplate: "https://a.example/?q={searchTerms}",
      isCustomEngine: true
    )
    XCTAssertEqual(
      QuickSearchItem(source: .engine(custom)).id,
      .customEngine("https://a.example/?q={searchTerms}")
    )

    XCTAssertEqual(QuickSearchItem(source: .aiChat).id, .aiChat)

    let vertical = BraveSearchVertical(kind: .images)

    XCTAssertEqual(
      QuickSearchItem(source: .braveVertical(vertical)).id,
      .braveVertical("brave-search-images")
    )
  }

  func testEngineAccessibilityTitleUsesDisplayNameNotShortName() {
    let brave = makeEngine(
      engineID: "bravesearch",
      shortName: OpenSearchEngine.EngineNames.brave
    )
    XCTAssertEqual(
      QuickSearchItem(source: .engine(brave)).accessibilityTitle,
      String(format: Strings.searchEngineFormatText, "Brave Search")
    )
  }

  // MARK: - quickSearchItems

  func testQuickSearchItemsIsEmptyWithoutSearchEngines() {
    let dataSource = SearchSuggestionDataSource(
      isPrivate: false,
      isAIChatAvailable: true,
      isPlaylistAvailable: false,
      searchEngines: nil
    )
    XCTAssertTrue(dataSource.quickSearchItems.isEmpty)
    XCTAssertFalse(dataSource.hasQuickSearchEngines)
  }

  func testQuickSearchItemsPreservesEngineOrderAndContainsNoAiChat() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
      ],
      defaultEngineName: "google.com"
    )

    XCTAssertEqual(
      dataSource.quickSearchItems.map(\.id),
      [.engine("google.com"), .engine("bing.com")]
    )
  }

  func testQuickSearchItemsExcludesDisabledEngines() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
        makeEngine(engineID: "ddg", shortName: "DuckDuckGo"),
      ],
      defaultEngineName: "google.com",
      disabledIDs: [.engine("bing.com")]
    )

    XCTAssertEqual(
      dataSource.quickSearchItems.map(\.id),
      [.engine("google.com"), .engine("ddg")]
    )
  }

  /// The default engine is pinned first and is never subject to the disabled list.
  func testQuickSearchItemsPrependsDefaultEngineWhenDisabled() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
      ],
      defaultEngineName: "google.com",
      disabledIDs: [.engine("google.com")]
    )

    XCTAssertEqual(
      dataSource.quickSearchItems.map(\.id),
      [.engine("google.com"), .engine("bing.com")]
    )
  }

  func testQuickSearchItemsAppliesStoredOrderAfterDefaultEngine() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
        makeEngine(engineID: "ddg", shortName: "DuckDuckGo"),
      ],
      defaultEngineName: "google.com",
      storedOrder: [.engine("ddg"), .engine("google.com"), .engine("bing.com")]
    )

    XCTAssertEqual(
      dataSource.quickSearchItems.map(\.id),
      [.engine("google.com"), .engine("ddg"), .engine("bing.com")]
    )
  }

  /// Switching the default engine must not drop the previous default's stored position.
  func testQuickSearchItemsDoesNotDuplicateDefaultEngine() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
      ],
      defaultEngineName: "bing.com",
      storedOrder: [.engine("google.com"), .engine("bing.com")]
    )

    XCTAssertEqual(
      dataSource.quickSearchItems.map(\.id),
      [.engine("bing.com"), .engine("google.com")]
    )
  }

  /// Fair Music Browser: Brave Search is only in the row as the user's own default.
  func testQuickSearchItemsLeaveOutBraveSearchUnlessItIsTheDefault() {
    let engines = [
      makeEngine(engineID: "google", shortName: "Google"),
      makeEngine(engineID: "bravesearch", shortName: OpenSearchEngine.EngineNames.brave),
      makeEngine(engineID: "bing", shortName: "Bing"),
    ]
    let googleDefault = makeDataSource(engines: engines, defaultEngineName: "google")
    XCTAssertEqual(
      googleDefault.quickSearchItems.map(\.id),
      [.engine("google"), .engine("bing")]
    )

    let braveDefault = makeDataSource(engines: engines, defaultEngineName: "bravesearch")
    XCTAssertEqual(
      braveDefault.quickSearchItems.map(\.id),
      [.engine("bravesearch"), .engine("google"), .engine("bing")]
    )
  }

  /// Fair Music Browser: the quick search settings screen lists the row's engines, so Brave Search
  /// isn't there (switched on) when it isn't the default.
  func testFairCatalogLeavesOutBraveSearch() {
    let engines = [
      makeEngine(engineID: "google", shortName: "Google"),
      makeEngine(engineID: "bravesearch", shortName: OpenSearchEngine.EngineNames.brave),
      makeEngine(engineID: "bing", shortName: "Bing"),
    ]
    XCTAssertEqual(
      QuickSearchItem.fairQuickSearchCatalog(from: engines, excludingDefault: engines[0]).map(\.id),
      [.engine("bing")]
    )
  }

  // MARK: - hasQuickSearchEngines

  func testHasQuickSearchEnginesIsFalseForDefaultEngineOnly() {
    let dataSource = makeDataSource(
      engines: [makeEngine(engineID: "google.com", shortName: "Google")],
      defaultEngineName: "google.com"
    )

    XCTAssertEqual(dataSource.quickSearchItems.map(\.id), [.engine("google.com")])
    XCTAssertFalse(dataSource.hasQuickSearchEngines)
  }

  func testHasQuickSearchEnginesIsFalseWhenEverythingElseIsDisabled() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
      ],
      defaultEngineName: "google.com",
      disabledIDs: [.engine("bing.com")]
    )

    XCTAssertEqual(dataSource.quickSearchItems.map(\.id), [.engine("google.com")])
    XCTAssertFalse(dataSource.hasQuickSearchEngines)
  }

  /// Fair Music Browser: no quick-search row above the keyboard, whatever engines there are.
  func testNoQuickSearchRowForMultipleEngines() {
    let dataSource = makeDataSource(
      engines: [
        makeEngine(engineID: "google.com", shortName: "Google"),
        makeEngine(engineID: "bing.com", shortName: "Bing"),
      ],
      defaultEngineName: "google.com"
    )

    XCTAssertFalse(dataSource.hasQuickSearchEngines)
  }
}
