// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SwiftUI

// Fair Music Browser v2: Carbon's flush secondary + primary pair, 48 tall, label leading and
// glyph trailing. Side by side; stacked (primary first) only when a label doesn't fit
// (DESIGN 3.6). Labels cap at 2x. In RTL the pair mirrors with the layout.
public struct FairButtonPair: View {
  public struct Item {
    public var title: String
    public var systemImage: String
    public var action: () -> Void

    public init(_ title: String, systemImage: String, action: @escaping () -> Void) {
      self.title = title
      self.systemImage = systemImage
      self.action = action
    }
  }

  private var secondary: Item
  private var primary: Item

  public init(secondary: Item, primary: Item) {
    self.secondary = secondary
    self.primary = primary
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 0) {
        button(secondary, isPrimary: false)
        button(primary, isPrimary: true)
      }
      VStack(spacing: 0) {
        button(primary, isPrimary: true)
        button(secondary, isPrimary: false)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
  }

  private func button(_ item: Item, isPrimary: Bool) -> some View {
    Button(action: item.action) {
      HStack(spacing: 8) {
        Text(item.title)
          .fairFont(.bodyCompact02)
          .lineLimit(1)
          .fixedSize()
        Spacer(minLength: 8)
        Image(systemName: item.systemImage)
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 48)
      .contentShape(.rect)
    }
    .buttonStyle(FairPairButtonStyle(isPrimary: isPrimary))
  }
}

private struct FairPairButtonStyle: ButtonStyle {
  var isPrimary: Bool

  /// Carbon `buttonSecondary` (#393939) in both themes.
  private static let secondaryFill = Color(white: 57.0 / 255.0)

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(Color.white)
      .background(isPrimary ? Color(braveSystemName: .buttonBackground) : Self.secondaryFill)
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}
