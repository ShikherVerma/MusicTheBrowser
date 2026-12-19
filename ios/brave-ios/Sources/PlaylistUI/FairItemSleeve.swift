// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import SwiftUI

// Fair Music Browser v2: `FairSleeve` fed by Brave's thumbnail loader (og:image, oEmbed or a
// video frame), falling back to the generated sleeve. Public so Browse's toast and Home use it.
public struct FairItemSleeve: View {
  public var title: String
  public var assetURL: URL?
  public var pageURL: URL?

  @StateObject private var thumbnailLoader = MediaThumbnailLoader()

  /// `title` is the display title (`FairTitle.split(_:).title`), which picks the generated sleeve.
  public init(title: String, assetURL: URL?, pageURL: URL?) {
    self.title = title
    self.assetURL = assetURL
    self.pageURL = pageURL
  }

  public var body: some View {
    FairSleeve(title: title, image: thumbnailLoader.image)
      .task(id: pageURL) {
        guard let assetURL, let pageURL else { return }
        try? await thumbnailLoader.loadThumbnail(assetURL: assetURL, pageURL: pageURL)
      }
  }
}
