// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Strings
import SwiftUI

// Fair Music Browser v2: Home's first-run picture of the whole idea (DESIGN 4.1, `01-first-run`):
// a web page playing, an arrow, then a stack of sleeves with a green check. Ink only, with no
// blue and no button shapes, so it reads as a picture and not a control (UX r1 #1).
struct FairHomeIllustration: View {
  var body: some View {
    GeometryReader { proxy in
      let width = proxy.size.width
      let unit = width / 400
      HStack(alignment: .center, spacing: 0) {
        page(unit: unit)
          .frame(width: 168 * unit, height: 124 * unit)
        Spacer(minLength: 0)
        arrow(unit: unit)
          .frame(width: 62 * unit, height: 20 * unit)
        Spacer(minLength: 0)
        sleeves(unit: unit)
          .frame(width: 124 * unit, height: 132 * unit)
      }
      .frame(width: width, height: proxy.size.height)
    }
    .aspectRatio(400 / 140, contentMode: .fit)
    .accessibilityElement()
    .accessibilityLabel(Strings.FairBrowse.homeIllustrationA11y)
    .accessibilityAddTraits(.isImage)
  }

  private var ink: Color { Color(braveSystemName: .textPrimary) }
  private var paper: Color { Color(braveSystemName: .containerBackground) }
  private var wash: Color { Color(braveSystemName: .dividerSubtle) }

  /// The browser window: three dots, a player with a play glyph, and two lines of text.
  private func page(unit: CGFloat) -> some View {
    let stroke = 2 * unit
    return VStack(spacing: 0) {
      HStack(spacing: 6 * unit) {
        ForEach(0..<3, id: \.self) { _ in
          Circle().fill(ink).frame(width: 6 * unit, height: 6 * unit)
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 10 * unit)
      .frame(height: 22 * unit)
      Rectangle().fill(ink).frame(height: stroke)
      VStack(alignment: .leading, spacing: 8 * unit) {
        ZStack {
          Rectangle().fill(wash)
          Image(systemName: "play.fill")
            .resizable()
            .scaledToFit()
            .frame(width: 16 * unit, height: 18 * unit)
            .foregroundStyle(ink)
        }
        .frame(height: 50 * unit)
        Rectangle().fill(ink).frame(width: 84 * unit, height: stroke)
        Rectangle().fill(Color(braveSystemName: .textSecondary)).frame(width: 54 * unit, height: stroke)
      }
      .padding(.horizontal, 16 * unit)
      .padding(.vertical, 12 * unit)
      .frame(maxHeight: .infinity, alignment: .top)
    }
    .background(paper)
    .overlay { Rectangle().strokeBorder(ink, lineWidth: stroke) }
  }

  private func arrow(unit: CGFloat) -> some View {
    Image(systemName: "arrow.forward")
      .resizable()
      .scaledToFit()
      .fontWeight(.light)
      .foregroundStyle(ink)
  }

  /// Kept songs: two sleeves behind, the front one with a note, and the green check.
  private func sleeves(unit: CGFloat) -> some View {
    let side = 104 * unit
    return ZStack(alignment: .topLeading) {
      Rectangle().fill(wash)
        .frame(width: side, height: side)
        .offset(x: 16 * unit, y: 0)
      Rectangle().fill(Color(braveSystemName: .textSecondary))
        .frame(width: side, height: side)
        .offset(x: 8 * unit, y: 8 * unit)
      ZStack {
        Rectangle().fill(paper)
        Image(systemName: "music.note")
          .resizable()
          .scaledToFit()
          .frame(width: 30 * unit, height: 36 * unit)
          .foregroundStyle(ink)
      }
      .frame(width: side, height: side)
      .overlay { Rectangle().strokeBorder(ink, lineWidth: 2 * unit) }
      .offset(x: 0, y: 16 * unit)
      ZStack {
        Circle().fill(Color(braveSystemName: .systemfeedbackSuccessIcon))
        Image(systemName: "checkmark")
          .font(.system(size: 14 * unit, weight: .bold))
          .foregroundStyle(Color.white)
      }
      .frame(width: 30 * unit, height: 30 * unit)
      .offset(x: side - 18 * unit, y: 0)
    }
  }
}
