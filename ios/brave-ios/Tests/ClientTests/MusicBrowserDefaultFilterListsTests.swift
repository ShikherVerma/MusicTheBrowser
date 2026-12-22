// Copyright 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Data
import Foundation
import Preferences
import XCTest

@testable import Brave

@MainActor
final class MusicBrowserDefaultFilterListsTests: XCTestCase {
  private let testDefaults = UserDefaults(suiteName: "music-browser-default-lists-tests")!

  override func setUp() async throws {
    try await super.setUp()
    DataController.sharedInMemory.initializeOnce()
    testDefaults.removePersistentDomain(forName: "music-browser-default-lists-tests")
  }

  private func makeAddedFlag() -> Preferences.Option<Bool> {
    return Preferences.Option<Bool>(
      key: "shields.music-browser-default-lists-added",
      default: false,
      container: testDefaults
    )
  }

  func testDefaultListsAreUniqueHTTPS() {
    let urls = MusicBrowserDefaultFilterLists.urls
    XCTAssertEqual(urls.count, 18)
    XCTAssertEqual(Set(urls).count, urls.count)
    XCTAssertTrue(urls.allSatisfy { $0.scheme == "https" })
    XCTAssertTrue(urls.contains(URL(string: "https://easylist.to/easylist/easylist.txt")!))
  }

  /// Our builds aren't "official": Brave's developer settings (its staging server, a 10-minute interval) must not
  /// come back with it.
  func testListsUpdateFromTheirPublicSourcesEverySixHours() {
    XCTAssertTrue(AdblockResourceDownloader.handledResources.isEmpty)
    XCTAssertEqual(
      ResourceDownloader<FilterListCustomURLDownloader.DownloadResource>.defaultFetchInterval,
      6 * 60 * 60
    )
  }

  func testUrlsToAddSkipsExistingAndKeepsOrder() {
    let urls = MusicBrowserDefaultFilterLists.urls
    let userURL = URL(string: "https://example.com/my-list.txt")!

    let toAdd = MusicBrowserDefaultFilterLists.urlsToAdd(existingURLs: [urls[1], userURL])

    XCTAssertEqual(toAdd, [urls[0]] + urls.dropFirst(2))
    XCTAssertEqual(MusicBrowserDefaultFilterLists.urlsToAdd(existingURLs: urls), [])
  }

  func testAddsEnabledDefaultListsOnce() {
    let storage = CustomFilterListStorage(persistChanges: false)
    let addedFlag = makeAddedFlag()

    let added = storage.addMusicBrowserDefaultListsIfNeeded(addedFlag: addedFlag)

    XCTAssertEqual(added.map(\.setting.externalURL), MusicBrowserDefaultFilterLists.urls)
    XCTAssertTrue(added.allSatisfy(\.setting.isEnabled))
    XCTAssertEqual(storage.filterListsURLs, added)
    XCTAssertTrue(addedFlag.value)

    // A second launch adds nothing
    XCTAssertEqual(storage.addMusicBrowserDefaultListsIfNeeded(addedFlag: addedFlag), [])
    XCTAssertEqual(storage.filterListsURLs.count, MusicBrowserDefaultFilterLists.urls.count)
  }

  func testRemovedDefaultListIsNotAddedAgain() {
    let storage = CustomFilterListStorage(persistChanges: false)
    let addedFlag = makeAddedFlag()
    storage.addMusicBrowserDefaultListsIfNeeded(addedFlag: addedFlag)

    // Removing it from the storage is what the user's delete does to this list; the Core Data
    // row's deletion is not under test here (deleting an in-memory row traps in the test host).
    let removed = storage.filterListsURLs.removeFirst()

    XCTAssertEqual(storage.addMusicBrowserDefaultListsIfNeeded(addedFlag: addedFlag), [])
    XCTAssertFalse(
      storage.filterListsURLs.contains { $0.setting.externalURL == removed.setting.externalURL }
    )
  }

  func testUpgradeKeepsUserListsAndSkipsDuplicates() {
    let storage = CustomFilterListStorage(persistChanges: false)
    let defaultURL = MusicBrowserDefaultFilterLists.urls[0]
    let userURL = URL(string: "https://example.com/my-list.txt")!
    storage.filterListsURLs = [
      FilterListCustomURL(externalURL: defaultURL, isEnabled: false, inMemory: true),
      FilterListCustomURL(externalURL: userURL, isEnabled: true, inMemory: true),
    ]

    let added = storage.addMusicBrowserDefaultListsIfNeeded(addedFlag: makeAddedFlag())

    XCTAssertEqual(
      added.map(\.setting.externalURL),
      Array(MusicBrowserDefaultFilterLists.urls.dropFirst())
    )
    XCTAssertEqual(storage.filterListsURLs.count, MusicBrowserDefaultFilterLists.urls.count + 1)
    // The user's choice for a list they already had is kept
    XCTAssertFalse(storage.filterListsURLs[0].setting.isEnabled)
  }

  func testBundledResourcesAreAValidResourceList() throws {
    let url = try XCTUnwrap(AdBlockGroupsManager.bundledResourcesURL)
    let resources = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]]
    )

    XCTAssertFalse(resources.isEmpty)
    XCTAssertTrue(resources.allSatisfy { $0["name"] is String && $0["content"] is String })
    XCTAssertTrue(resources.contains { $0["name"] as? String == "brave-fix.js" })
    XCTAssertEqual(AdBlockGroupsManager.bundledResourcesVersion, "0")
  }
}
