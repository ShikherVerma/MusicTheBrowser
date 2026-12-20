// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SwiftUI
import UIKit

// Fair Music Browser v2: a song's square sleeve (DESIGN 3.4). The page's artwork when there is
// some, otherwise a flat Carbon tile with the title's first letter. Size it with `.frame`.
public struct FairSleeve: View {
  public var title: String
  public var image: UIImage?

  public init(title: String, image: UIImage? = nil) {
    self.title = title
    self.image = image
  }

  /// Carbon palette steps for generated sleeves: Teal 70, Green 60, Gray 80, Yellow 30,
  /// Cool gray 60, Orange 40 (`fair_sleeve_0…5` in Carbon.xcassets).
  public nonisolated static let paletteCount = 6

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

  /// Yellow 30 and Orange 40 take Gray 100 ink; the darker steps take white.
  private static func usesDarkInk(_ index: Int) -> Bool {
    index == 3 || index == 5
  }

  public var body: some View {
    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else {
          generated
        }
      }
      .clipped()
      .overlay {
        Rectangle()
          .strokeBorder(Color(braveSystemName: .dividerSubtle), lineWidth: 1)
      }
      .accessibilityHidden(true)
  }

  private var generated: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      let index = Self.paletteIndex(for: title)
      Color("fair_sleeve_\(index)", bundle: .module)
        .overlay(alignment: .topTrailing) {
          // Cropped vinyl grooves keep fallback artwork recognizable at row size.
          ZStack {
            ForEach(1...4, id: \.self) { ring in
              Circle()
                .stroke(lineWidth: max(1, side / 64))
                .frame(width: side * CGFloat(ring) * 0.21)
            }
          }
          .foregroundStyle((Self.usesDarkInk(index) ? Color.black : Color.white).opacity(0.32))
          .offset(x: side * 0.18, y: -side * 0.18)
        }
        .overlay(alignment: .bottomLeading) {
          if let mark = Self.mark(for: title) {
            Text(verbatim: mark)
              .font(.system(size: side * 0.6, weight: .light))
              .foregroundStyle(Self.usesDarkInk(index) ? Color(white: 22.0 / 255.0) : Color.white)
              .lineLimit(1)
              .fixedSize()
              // Sit the letter's baseline, not its descender, on the 10% inset.
              .alignmentGuide(.bottom) { $0[.lastTextBaseline] }
              .padding(.leading, side * 0.1)
              .offset(y: -side * 0.1)
          }
        }
    }
  }
}

#if DEBUG
#Preview {
  HStack {
    ForEach(["Gymnopédie No. 1", "Nocturne in E-flat", "Raindrop", "Bach"], id: \.self) {
      FairSleeve(title: $0).frame(width: 72, height: 72)
    }
  }
}
#endif
