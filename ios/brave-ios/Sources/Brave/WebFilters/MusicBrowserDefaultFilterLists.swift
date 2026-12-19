// Copyright 2026 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Music Browser: Brave's own filter lists arrive through Brave's component updater, which needs
/// Brave's services key, so this fork never gets them. Instead the public sources behind Brave's
/// default lists (adblock-resources `filter_lists/list_catalog.json`: default adblock, privacy,
/// iOS-specific, first-party, cookie notices, mobile app promos) are added once as ordinary custom
/// filter lists. They download straight from their hosts, compile into the engine and the WebKit
/// content blockers like a list the user added, and can be removed in Settings.
///
/// Same lists as `kMusicBrowserDefaultLists` in
/// `components/brave_shields/core/browser/ad_block_subscription_service_manager.cc` (Android),
/// plus `brave-ios-specific.txt`, Brave's default-enabled iOS list.
enum MusicBrowserDefaultFilterLists {
  private static let uBlockFilters =
    "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/"
  private static let braveLists = "https://raw.githubusercontent.com/brave/adblock-lists/master/"

  static let urls: [URL] = urlStrings.map { URL(string: $0)! }

  // Explicitly typed so the `+` concatenations type-check quickly.
  private static let urlStrings: [String] = [
    "https://easylist.to/easylist/easylist.txt",
    "https://easylist.to/easylist/easyprivacy.txt",
    uBlockFilters + "filters.txt",
    uBlockFilters + "filters-general.txt",
    uBlockFilters + "badware.txt",
    uBlockFilters + "privacy.txt",
    uBlockFilters + "resource-abuse.txt",
    uBlockFilters + "unbreak.txt",
    uBlockFilters + "quick-fixes.txt",
    braveLists + "brave-unbreak.txt",
    braveLists + "brave-lists/brave-specific.txt",
    braveLists + "brave-lists/brave-unbreak.txt",
    braveLists + "brave-lists/brave-android-specific.txt",
    braveLists + "brave-lists/brave-ios-specific.txt",
    braveLists + "brave-lists/brave-firstparty.txt",
    "https://secure.fanboy.co.nz/fanboy-cookiemonster_ubo.txt",
    uBlockFilters + "annoyances-cookies.txt",
    "https://secure.fanboy.co.nz/fanboy-mobile-notifications.txt",
  ]

  /// The default list URLs that are not in `existingURLs`, in default-list order.
  static func urlsToAdd(existingURLs: [URL]) -> [URL] {
    return urls.filter { !existingURLs.contains($0) }
  }
}
