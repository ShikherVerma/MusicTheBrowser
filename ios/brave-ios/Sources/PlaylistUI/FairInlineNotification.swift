// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import Strings
import SwiftUI

/// Fair Music Browser v2: Carbon's inline notification in Music: a 3 pt status stripe on the
/// leading edge, a glyph, a title and/or body, and an optional close button (DESIGN 4.3, 4.8).
struct FairInlineNotification: View {
  enum Kind {
    case success
    case neutral
  }

  var kind: Kind
  var systemImage: String
  var title: String?
  var message: String
  var onClose: (() -> Void)?

  private var stripe: Color {
    switch kind {
    case .success: return Color(braveSystemName: .systemfeedbackSuccessIcon)
    case .neutral: return Color(braveSystemName: .dividerStrong)
    }
  }

  private var glyphColor: Color {
    switch kind {
    case .success: return Color(braveSystemName: .systemfeedbackSuccessIcon)
    case .neutral: return Color(braveSystemName: .textPrimary)
    }
  }

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: systemImage)
        .font(.system(size: 20))
        .foregroundStyle(glyphColor)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        if let title {
          Text(title)
            .fairFont(.headingCompact01)
            .foregroundStyle(Color(braveSystemName: .textPrimary))
        }
        Text(message)
          .fairFont(.bodyCompact01)
          .foregroundStyle(
            title == nil
              ? Color(braveSystemName: .textPrimary) : Color(braveSystemName: .textSecondary)
          )
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      if let onClose {
        Button(action: onClose) {
          Image(systemName: "xmark")
            .font(.system(size: 16))
            .foregroundStyle(Color(braveSystemName: .textPrimary))
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.FairMusicUI.close)
        .padding(.vertical, -12)
        .padding(.trailing, -8)
      }
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .background(Color(braveSystemName: .containerBackground))
    .overlay(alignment: .leading) {
      Rectangle().fill(stripe).frame(width: 3)
    }
  }
}
