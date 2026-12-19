// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Strings
import SwiftUI
import UIKit

// Fair Music Browser v2: the Fair kit's "More Fair apps" (kit rule 1, DESIGN 4.7 and 8). The
// catalog is bundled (`Images.xcassets/FairCatalog`), so there are no network calls of ours and
// no web view; rows open the App Store product page tagged `ct=app-fairmusicbrowser`.

struct FairCatalogEntry: Decodable, Identifiable, Equatable {
  var slug: String
  var name: String
  var tagline: String
  var appStore: String

  var id: String { slug }

  enum CodingKeys: String, CodingKey {
    case slug, name, tagline
    case appStore = "app_store"
  }

  /// The kit's translated tagline when the i18n lane ships one, else the catalog's English.
  var localizedTagline: String {
    Bundle.module.localizedString(
      forKey: "FairMusic.catalog.tagline.\(slug)",
      value: tagline,
      table: "FairMusic"
    )
  }

  /// The App Store page with this app's campaign tag (kit rule 1).
  var storeURL: URL? {
    guard var components = URLComponents(string: appStore) else { return nil }
    components.queryItems = (components.queryItems ?? []) + [
      URLQueryItem(name: "ct", value: "app-\(FairCatalog.currentSlug)")
    ]
    return components.url
  }

  /// The bundled 128 px icon, when the app ships one for this slug.
  var icon: UIImage? {
    UIImage(named: "fair-catalog-\(slug)", in: .module, compatibleWith: nil)
  }
}

struct FairCatalog: Decodable {
  static let currentSlug = "fairmusicbrowser"
  /// The rows Settings shows, ordered for a music app (DESIGN 4.7).
  static let settingsSlugs = ["fairremote", "fairalarm", "fairtimer"]

  var apps: [FairCatalogEntry]
  var games: [FairCatalogEntry]

  static let bundled: FairCatalog = {
    guard let asset = NSDataAsset(name: "fair-catalog", bundle: .module),
      let catalog = try? JSONDecoder().decode(FairCatalog.self, from: asset.data)
    else { return FairCatalog(apps: [], games: []) }
    return FairCatalog(
      apps: catalog.apps.filter { $0.slug != currentSlug },
      games: catalog.games.filter { $0.slug != currentSlug }
    )
  }()

  var settingsApps: [FairCatalogEntry] {
    Self.settingsSlugs.compactMap { slug in apps.first { $0.slug == slug } }
  }
}

/// One catalog row: the 40 pt icon, the name (a brand, never translated) and the tagline. At AX
/// sizes the icon sits above the text.
struct FairCatalogRow: View {
  var entry: FairCatalogEntry
  @Environment(\.openURL) private var openURL
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    Button {
      if let url = entry.storeURL { openURL(url) }
    } label: {
      HStack(spacing: 16) {
        contentLayout {
          icon
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: entry.name)
              .fairFont(.bodyCompact02)
              .foregroundStyle(Color(braveSystemName: .textPrimary))
            Text(entry.localizedTagline)
              .fairFont(.bodyCompact01)
              .foregroundStyle(Color(braveSystemName: .textSecondary))
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        Image(systemName: "chevron.forward")
          .foregroundStyle(Color(braveSystemName: .iconSecondary))
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(minHeight: 64)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isLink)
  }

  private var contentLayout: AnyLayout {
    dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
  }

  @ViewBuilder private var icon: some View {
    if let image = entry.icon {
      Image(uiImage: image)
        .resizable()
        .scaledToFit()
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    } else {
      FairSleeve(title: entry.name)
        .frame(width: 40, height: 40)
    }
  }
}

/// "See all Fair apps": two sections, Fair Apps and Fair Games, from the bundled catalog.
struct FairMoreAppsView: View {
  var catalog: FairCatalog = .bundled

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        section(Strings.FairBrowse.moreFairApps, catalog.apps)
        section(Strings.FairBrowse.moreFairGames, catalog.games)
      }
    }
    .background(Color(braveSystemName: .pageBackground))
    .navigationTitle(Strings.FairBrowse.settingsMoreFair)
    .navigationBarTitleDisplayMode(.inline)
  }

  @ViewBuilder
  private func section(_ title: String, _ entries: [FairCatalogEntry]) -> some View {
    if !entries.isEmpty {
      FairSettingsSectionHeader(title: title)
      VStack(spacing: 0) {
        ForEach(entries) { entry in
          FairCatalogRow(entry: entry)
          if entry != entries.last {
            FairSettingsDivider()
          }
        }
      }
      .background(Color(braveSystemName: .containerBackground))
    }
  }
}
