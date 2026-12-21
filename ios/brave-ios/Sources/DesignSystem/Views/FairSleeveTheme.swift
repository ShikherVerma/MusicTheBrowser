// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SwiftUI
import UIKit

// Fair Music Browser v3, direction A "Sleeve" (design/fmb-music-player-v3): warm paper by day,
// walnut by night, New York serif titles and one terracotta accent. Shared by Music and Browse.
public enum FairSleeveTheme {
  private static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
    UIColor { traits in
      let rgb = traits.userInterfaceStyle == .dark ? dark : light
      return UIColor(
        red: CGFloat((rgb >> 16) & 0xff) / 255,
        green: CGFloat((rgb >> 8) & 0xff) / 255,
        blue: CGFloat(rgb & 0xff) / 255,
        alpha: 1
      )
    }
  }

  /// The page: paper (light) or walnut (dark).
  public static let paperUIColor = dynamic(light: 0xf2ece2, dark: 0x16120f)
  /// Cards that sit on the page: the mini player, the kept ticket, Up next.
  public static let raisedUIColor = dynamic(light: 0xfbf8f2, dark: 0x221c17)
  /// The address field and other chips on the paper.
  public static let chipUIColor = dynamic(light: 0xe8e0d3, dark: 0x2a221c)
  public static let inkUIColor = dynamic(light: 0x1f1a15, dark: 0xf2e9da)
  public static let inkSecondaryUIColor = dynamic(light: 0x77695b, dark: 0xa59581)
  public static let lineUIColor = dynamic(light: 0xe2d8c9, dark: 0x342a21)
  public static let accentUIColor = dynamic(light: 0xc4472a, dark: 0xea6b42)
  /// The wooden edge the "Kept lately" covers stand on.
  public static let shelfUIColor = dynamic(light: 0xd6c6ae, dark: 0x3a2f25)

  public static let paper = Color(uiColor: paperUIColor)
  public static let raised = Color(uiColor: raisedUIColor)
  public static let chip = Color(uiColor: chipUIColor)
  public static let ink = Color(uiColor: inkUIColor)
  public static let inkSecondary = Color(uiColor: inkSecondaryUIColor)
  public static let line = Color(uiColor: lineUIColor)
  public static let accent = Color(uiColor: accentUIColor)
  public static let shelf = Color(uiColor: shelfUIColor)

  /// Mix card tints, one per mix kind, light and dark.
  public static let mixTints: [Color] = [
    Color(uiColor: dynamic(light: 0xead7c4, dark: 0x3b2a22)),
    Color(uiColor: dynamic(light: 0xe4cfc4, dark: 0x2d1d1a)),
    Color(uiColor: dynamic(light: 0xd5dccf, dark: 0x1e2a29)),
  ]
}

extension View {
  /// Fair Music Browser v3: New York, medium, scaled with Dynamic Type from `size`.
  public func fairSerif(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> some View {
    modifier(FairSerifModifier(size: size, style: style))
  }
}

private struct FairSerifModifier: ViewModifier {
  var size: CGFloat
  var style: Font.TextStyle
  @ScaledMetric private var scale: CGFloat = 1

  init(size: CGFloat, style: Font.TextStyle) {
    self.size = size
    self.style = style
    _scale = ScaledMetric(wrappedValue: 1, relativeTo: style)
  }

  func body(content: Content) -> some View {
    content.font(.system(size: size * scale, weight: .medium, design: .serif))
  }
}
