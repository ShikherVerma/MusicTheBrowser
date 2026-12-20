// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UIKit

// Music Browser: the same content switcher in Browse and Music.
public struct ModeSwitcher: View {
  public enum Mode: String, CaseIterable {
    case browse = "Browse"
    case music = "Music"

    // Fair Music Browser v2: the segment labels are translated; `rawValue` stays the identifier.
    var title: String {
      switch self {
      case .browse:
        return NSLocalizedString(
          "FairMusic.mode.browse",
          tableName: "FairMusic",
          bundle: .module,
          value: "Browse",
          comment: "Mode switch segment that shows the web browser."
        )
      case .music:
        return NSLocalizedString(
          "FairMusic.mode.music",
          tableName: "FairMusic",
          bundle: .module,
          value: "Music",
          comment: "Mode switch segment that shows the kept songs."
        )
      }
    }
  }

  /// Fair Music Browser v2: songs kept while Browse showed, since Music was last opened. Browse
  /// raises it when the "Kept in Music" toast hides; showing the Music switch resets it.
  public static let unseenKeptCountKey = "fairMusic.unseenKeptCount"

  public let selection: Mode
  public var onSelect: (Mode) -> Void

  @AppStorage(ModeSwitcher.unseenKeptCountKey) private var unseenKeptCount = 0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  public init(selection: Mode, onSelect: @escaping (Mode) -> Void) {
    self.selection = selection
    self.onSelect = onSelect
  }

  // Fair Music Browser v2: the Music segment's lasting "was it kept?" answer (DESIGN 3.3).
  private var showsKeptBadge: Bool {
    selection == .browse && unseenKeptCount > 0
  }

  public var body: some View {
    HStack(spacing: 0) {
      ForEach(Mode.allCases, id: \.self) { mode in
        Button {
          if mode != selection { onSelect(mode) }
        } label: {
          HStack(spacing: 6) {
            Spacer(minLength: 0)
            if !dynamicTypeSize.isAccessibilitySize && mode.title.count <= 7 {
              Image(systemName: mode == .browse ? "safari" : "music.note.list")
                .font(.system(size: 15, weight: .medium))
                .accessibilityHidden(true)
            }
            Text(mode.title)
              // Fair Music Browser v2: selection is shown by weight too, not by colour alone.
              .fontWeight(mode == selection ? .semibold : .regular)
              .fairFont(.bodyCompact02)
              .multilineTextAlignment(.center)
              // Music Browser: keep each mode name whole in the fixed navigation strip at AX sizes.
              .lineLimit(1)
              .minimumScaleFactor(0.5)
            if mode == .music && showsKeptBadge {
              keptBadge
            }
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 8)
          .frame(
            minWidth: 96,
            maxWidth: .infinity,
            minHeight: dynamicTypeSize.isAccessibilitySize ? 52 : 48,
            alignment: .center
          )
          .foregroundStyle(
            Color(braveSystemName: mode == selection ? .schemesInverseOnSurface : .textSecondary)
          )
          .background(mode == selection ? Color(braveSystemName: .textPrimary) : .clear)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selection)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(String(format: Self.modeA11yFormat, mode.title))
        .accessibilityValue(accessibilityValue(for: mode))
        .accessibilityAddTraits(mode == selection ? .isSelected : [])
        .accessibilityIdentifier("FairMode.\(mode.rawValue)")
      }
    }
    // Fair Music Browser v2: labels cap at 1.3x (DESIGN 3.6).
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: selection)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: showsKeptBadge)
    .fixedSize(horizontal: false, vertical: true)
    .background(Color(braveSystemName: .pageBackground))
    .clipShape(.rect(cornerRadius: 4))
    .overlay {
      RoundedRectangle(cornerRadius: 4)
        .strokeBorder(Color(braveSystemName: .textPrimary), lineWidth: 1)
        .allowsHitTesting(false)
    }
    .accessibilityElement(children: .contain)
    .onAppear {
      // Fair Music Browser v2: opening Music answers "was it kept?", so the badge clears.
      if selection == .music, unseenKeptCount != 0 { unseenKeptCount = 0 }
    }
  }

  private var keptBadge: some View {
    ZStack {
      Circle().fill(Color(braveSystemName: .systemfeedbackSuccessIcon))
      Image(systemName: "checkmark")
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(Color.white)
    }
    .frame(width: 16, height: 16)
    .transition(.opacity)
    .accessibilityHidden(true)
  }

  private func accessibilityValue(for mode: Mode) -> String {
    let index = (Mode.allCases.firstIndex(of: mode) ?? 0) + 1
    let position = String(format: Self.positionFormat, index, Mode.allCases.count)
    if mode == .music && showsKeptBadge {
      return "\(position), \(Self.keptBadgeA11y)"
    }
    return position
  }

  private static let modeA11yFormat = NSLocalizedString(
    "FairMusic.mode.a11y",
    tableName: "FairMusic",
    bundle: .module,
    value: "Mode, %@",
    comment: "VoiceOver label of a mode switch segment. %@ is 'Browse' or 'Music'."
  )
  private static let positionFormat = NSLocalizedString(
    "FairMusic.mode.position",
    tableName: "FairMusic",
    bundle: .module,
    value: "%1$d of %2$d",
    comment: "VoiceOver value of a mode switch segment, e.g. '1 of 2'."
  )
  private static let keptBadgeA11y = NSLocalizedString(
    "FairMusic.mode.music.badge.a11y",
    tableName: "FairMusic",
    bundle: .module,
    value: "New songs kept",
    comment: "VoiceOver addition on the Music segment while it shows the kept check."
  )
}

// A UIHostingConfiguration avoids an unparented UIHostingController inside a UIButton.
public final class ModeSwitcherHost: UIView {
  private let content: UIView

  public init(selection: ModeSwitcher.Mode, onSelect: @escaping (ModeSwitcher.Mode) -> Void) {
    content = UIHostingConfiguration {
      ModeSwitcher(selection: selection, onSelect: onSelect)
    }
    .margins(.all, 0)
    .makeContentView()
    super.init(frame: .zero)
    content.translatesAutoresizingMaskIntoConstraints = false
    addSubview(content)
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: leadingAnchor),
      content.trailingAnchor.constraint(equalTo: trailingAnchor),
      content.topAnchor.constraint(equalTo: topAnchor),
      content.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  public override var intrinsicContentSize: CGSize {
    content.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }
}
