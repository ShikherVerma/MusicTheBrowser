// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SwiftUI
import UIKit

// Fair Music Browser v3 "Sleeve": a song's square sleeve. The page's artwork when there is some
// (already cropped square by the loader), otherwise a letterpress sleeve: a pale paper card with
// the title's first letter in italic serif, a coloured band, and from 88 pt up the title and the
// artist printed under the band. Size it with `.frame`.
public struct FairSleeve: View {
  public var title: String
  public var subtitle: String?
  public var image: UIImage?

  /// `title` is the display title (`FairTitle.split(_:).title`) and picks the paper and band;
  /// `subtitle` is the artist line printed on large sleeves.
  public init(title: String, subtitle: String? = nil, image: UIImage? = nil) {
    self.title = title
    self.subtitle = subtitle
    self.image = image
  }

  /// Paper and band pairs for letterpress sleeves: sage, sand, blush, mist, straw, lilac.
  nonisolated static let letterpressPalette: [(paper: UInt32, band: UInt32)] = [
    (0xdfe3dc, 0x3f6a5f),
    (0xead8c0, 0xc4472a),
    (0xecd9d2, 0x8c3b3b),
    (0xd9dfe6, 0x2f4b6e),
    (0xefe1b8, 0x6b5a2a),
    (0xe1dbe6, 0x5a4a78),
  ]

  public nonisolated static var paletteCount: Int { letterpressPalette.count }

  /// A stable palette index for `title` (FNV-1a over its Unicode scalars, so it is the same
  /// on every launch, unlike `hashValue`).
  public nonisolated static func paletteIndex(for title: String) -> Int {
    var hash: UInt32 = 2_166_136_261
    for scalar in title.unicodeScalars {
      hash ^= scalar.value
      hash = hash &* 16_777_619
    }
    return Int(hash % UInt32(paletteCount))
  }

  /// The sleeve's mark: the title's first letter or digit, uppercased.
  public nonisolated static func mark(for title: String) -> String? {
    title.first(where: { $0.isLetter || $0.isNumber }).map { String($0).uppercased() }
  }

  private static func color(_ rgb: UInt32) -> Color {
    Color(
      red: Double((rgb >> 16) & 0xff) / 255,
      green: Double((rgb >> 8) & 0xff) / 255,
      blue: Double(rgb & 0xff) / 255
    )
  }

  private static let letterpressInk = color(0x2b211a)

  public var body: some View {
    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else {
          letterpress
        }
      }
      .clipShape(.rect(cornerRadius: 3))
      .overlay {
        RoundedRectangle(cornerRadius: 3)
          .strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5)
      }
      .accessibilityHidden(true)
  }

  private var letterpress: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      let palette = Self.letterpressPalette[Self.paletteIndex(for: title)]
      let ink = Self.letterpressInk
      ZStack(alignment: .topLeading) {
        Self.color(palette.paper)
        Self.color(palette.band)
          .frame(height: max(2, side * 0.06))
          .offset(y: side * 0.62)
        if let mark = Self.mark(for: title) {
          Text(verbatim: mark)
            .font(.system(size: side * 0.6, weight: .regular, design: .serif).italic())
            .foregroundStyle(ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.leading, side * 0.09)
            .offset(y: -side * 0.04)
        }
        if side >= 88 {
          VStack(alignment: .leading, spacing: 2) {
            Text(title)
              .font(.system(size: side * 0.105, weight: .medium, design: .serif))
            if let subtitle, !subtitle.isEmpty {
              Text(subtitle.uppercased())
                .font(.system(size: side * 0.065, weight: .medium))
                .tracking(side * 0.004)
                .opacity(0.6)
            }
          }
          .lineLimit(1)
          .foregroundStyle(ink)
          .padding(.horizontal, side * 0.09)
          .padding(.bottom, side * 0.08)
          .frame(width: side, height: side, alignment: .bottomLeading)
        }
      }
      .frame(width: side, height: side, alignment: .topLeading)
      .clipped()
      // Never scale the printed sleeve with Dynamic Type; its sizes follow the sleeve.
      .environment(\.dynamicTypeSize, .large)
    }
  }
}

extension FairSleeve {
  /// The letterpress sleeve as an image, for surfaces iOS draws itself (the Lock Screen).
  @MainActor public static func renderedImage(
    title: String,
    subtitle: String?,
    side: CGFloat
  ) -> UIImage? {
    let renderer = ImageRenderer(
      content: FairSleeve(title: title, subtitle: subtitle).frame(width: side, height: side)
    )
    renderer.scale = 1
    return renderer.uiImage
  }
}

#if DEBUG
#Preview {
  HStack {
    FairSleeve(title: "Pehli Baarish", subtitle: "Paresh Pahuja").frame(width: 104, height: 104)
    FairSleeve(title: "Wonderboy", subtitle: "Tenacious D").frame(width: 104, height: 104)
    FairSleeve(title: "Raindrop").frame(width: 48, height: 48)
  }
  .padding()
}
#endif
