// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Strings
import UIKit

// Fair Music Browser v2: the one-line "Open a result and press play" strip directly above the
// address field after a search, until the first song is kept (DESIGN 4.1b, map 6b). The text is
// textPrimary, not the quietest grey (UX r2 #5).
final class FairSearchHint: UIView {
  var onClose: (() -> Void)?

  private let topRule = UIView()
  private let glyph = UIImageView(image: UIImage(systemName: "info.circle"))
  private let label = UILabel()
  private let closeButton = UIButton(type: .system)

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = UIColor(braveSystemName: .pageBackground)
    topRule.backgroundColor = UIColor(braveSystemName: .dividerSubtle)

    glyph.tintColor = UIColor(braveSystemName: .textPrimary)
    glyph.contentMode = .scaleAspectFit
    glyph.setContentHuggingPriority(.required, for: .horizontal)
    glyph.isAccessibilityElement = false

    label.text = Strings.FairBrowse.homeHint
    label.textColor = UIColor(braveSystemName: .textPrimary)
    label.numberOfLines = 0
    label.adjustsFontForContentSizeCategory = true

    closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
    closeButton.tintColor = UIColor(braveSystemName: .textPrimary)
    closeButton.accessibilityLabel = Strings.FairBrowse.close
    closeButton.setContentHuggingPriority(.required, for: .horizontal)
    closeButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)

    let row = UIStackView(arrangedSubviews: [glyph, label, closeButton])
    row.axis = .horizontal
    row.alignment = .center
    row.spacing = 12
    row.translatesAutoresizingMaskIntoConstraints = false
    topRule.translatesAutoresizingMaskIntoConstraints = false
    addSubview(topRule)
    addSubview(row)
    NSLayoutConstraint.activate([
      topRule.topAnchor.constraint(equalTo: topAnchor),
      topRule.leadingAnchor.constraint(equalTo: leadingAnchor),
      topRule.trailingAnchor.constraint(equalTo: trailingAnchor),
      topRule.heightAnchor.constraint(equalToConstant: 1),
      row.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
      row.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -8),
      row.topAnchor.constraint(equalTo: topAnchor, constant: 1),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      heightAnchor.constraint(greaterThanOrEqualToConstant: 40),
      glyph.widthAnchor.constraint(equalToConstant: 16),
      closeButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
      closeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 40),
    ])

    updateFont()
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
      (self: FairSearchHint, _: UITraitCollection) in
      self.updateFont()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  private func updateFont() {
    label.font = FairType.bodyCompact01.uiFont(compatibleWith: traitCollection)
  }
}
