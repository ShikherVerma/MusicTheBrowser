// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Strings
import UIKit

// Fair Music Browser v2: the address field's lasting record of the page's song, in the slot
// before reload (DESIGN 3.5, `09-states.png`): a neutral ring while keeping, a check and "Kept",
// or a slashed circle and "Not kept". Words, not colour alone, once the outcome is known; where
// the address needs their room the sign shows alone (`showsWords`).
final class FairKeptStatusLabel: UIView {
  enum Status: Equatable {
    case keeping, kept, notKept

    init?(_ state: PlaylistURLBarButton.State) {
      switch state {
      case .keeping: self = .keeping
      case .addedToPlaylist: self = .kept
      case .notKept: self = .notKept
      case .addToPlaylist, .none: return nil
      }
    }

    var title: String {
      switch self {
      case .keeping: return Strings.FairBrowse.addressKeeping
      case .kept: return Strings.FairBrowse.addressKept
      case .notKept: return Strings.FairBrowse.addressNotKept
      }
    }
  }

  var status: Status? {
    didSet {
      guard status != oldValue else { return }
      update()
    }
  }

  /// The words beside the sign. The address field hides them when the whole address wouldn't
  /// fit beside them (`TabLocationView`); the button's accessibility label still says them.
  var showsWords = true {
    didSet {
      guard showsWords != oldValue else { return }
      update()
    }
  }

  /// The room the words take beside the sign, whether they show or not.
  var wordsWidth: CGFloat {
    guard let status, status != .keeping else { return 0 }
    let text = status.title as NSString
    return ceil(text.size(withAttributes: [.font: label.font as Any]).width) + stackSpacing
  }

  private let stackSpacing: CGFloat = 3
  private let ring = UIActivityIndicatorView(style: .medium)
  private let glyph = UIImageView()
  private let label = UILabel()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isAccessibilityElement = false

    ring.hidesWhenStopped = true
    ring.color = UIColor(braveSystemName: .textSecondary)
    glyph.contentMode = .scaleAspectFit
    label.textColor = UIColor(braveSystemName: .textSecondary)
    label.adjustsFontForContentSizeCategory = false
    label.setContentCompressionResistancePriority(.required, for: .horizontal)

    let stack = UIStackView(arrangedSubviews: [ring, glyph, label])
    stack.axis = .horizontal
    stack.alignment = .center
    // Tight, so "music.youtube.com ✓ Kept" fits the round chip.
    stack.spacing = stackSpacing
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor),
      glyph.widthAnchor.constraint(equalToConstant: 16),
      glyph.heightAnchor.constraint(equalToConstant: 16),
    ])

    updateFont()
    update()
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
      (self: FairKeptStatusLabel, _: UITraitCollection) in
      self.updateFont()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  private func updateFont() {
    // The field's text caps where Brave caps the address field.
    label.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(
      for: .systemFont(ofSize: FairType.bodyCompact01.size),
      maximumPointSize: 22,
      compatibleWith: traitCollection
    )
  }

  private func update() {
    isHidden = status == nil
    label.text = status?.title
    // Fair Music Browser v3: while keeping, the ring alone, so the address keeps its room (the
    // button's accessibility label still says "Keeping").
    label.isHidden = status == .keeping || !showsWords
    // Fair Music Browser v3 "Sleeve": "✓ Kept" in the terracotta accent.
    label.textColor =
      status == .kept ? FairSleeveTheme.accentUIColor : UIColor(braveSystemName: .textSecondary)
    switch status {
    case .keeping:
      glyph.isHidden = true
      ring.startAnimating()
    case .kept:
      ring.stopAnimating()
      glyph.isHidden = false
      glyph.image = UIImage(systemName: "checkmark")
      glyph.tintColor = FairSleeveTheme.accentUIColor
    case .notKept:
      ring.stopAnimating()
      glyph.isHidden = false
      glyph.image = UIImage(systemName: "nosign")
      glyph.tintColor = UIColor(braveSystemName: .textSecondary)
    case nil:
      ring.stopAnimating()
      glyph.isHidden = true
    }
  }
}
