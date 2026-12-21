// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import Strings
import SwiftUI

/// Fair Music Browser v3 "Sleeve": a notice in Music, drawn like the "Kept in Music" ticket: a
/// raised card with a hairline border, an optional small-caps label in terracotta, a New York
/// title, the message, and an optional close button.
struct FairInlineNotification: View {
  /// Small caps above the title ("KEPT"); the accent marks a good outcome.
  var label: String?
  /// A quiet glyph for a state without a label (offline).
  var systemImage: String?
  var title: String?
  var message: String
  var onClose: (() -> Void)?

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      if let systemImage {
        Image(systemName: systemImage)
          .font(.system(size: 17))
          .foregroundStyle(FairSleeveTheme.inkSecondary)
          .padding(.top, 1)
          .accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 2) {
        if let label {
          Text(label.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(FairSleeveTheme.accent)
        }
        if let title {
          Text(title)
            .fairSerif(18, relativeTo: .headline)
            .foregroundStyle(FairSleeveTheme.ink)
        }
        Text(message)
          .font(.subheadline)
          .foregroundStyle(title == nil ? FairSleeveTheme.ink : FairSleeveTheme.inkSecondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      if let onClose {
        Button(action: onClose) {
          Image(systemName: "xmark")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(FairSleeveTheme.inkSecondary)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.FairMusicUI.close)
        .padding(.vertical, -10)
        .padding(.trailing, -10)
      }
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .background(FairSleeveTheme.raised, in: .rect(cornerRadius: 16))
    .overlay {
      RoundedRectangle(cornerRadius: 16).strokeBorder(FairSleeveTheme.line, lineWidth: 1)
    }
  }
}
