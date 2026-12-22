// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import SwiftUI

// Fair Music Browser v2: `FairSleeve` fed by Brave's thumbnail loader (og:image, oEmbed or a
// video frame, cropped square), falling back to the letterpress sleeve. Public so Browse's
// ticket, the Music button and Home use it.
public struct FairItemSleeve: View {
  public var title: String
  public var subtitle: String?
  public var assetURL: URL?
  public var pageURL: URL?

  @StateObject private var thumbnailLoader = MediaThumbnailLoader()

  /// `title` is the display title (`FairTitle.split(_:).title`), which picks the letterpress
  /// sleeve; `subtitle` is the artist printed on large ones.
  public init(title: String, subtitle: String? = nil, assetURL: URL?, pageURL: URL?) {
    self.title = title
    self.subtitle = subtitle
    self.assetURL = assetURL
    self.pageURL = pageURL
  }

  public var body: some View {
    FairSleeve(title: title, subtitle: subtitle, image: thumbnailLoader.image)
      // A page that changes songs in place can name its new song before its media is known.
      .task(id: [assetURL, pageURL]) {
        guard let assetURL, let pageURL else { return }
        try? await thumbnailLoader.loadThumbnail(assetURL: assetURL, pageURL: pageURL)
      }
  }
}
