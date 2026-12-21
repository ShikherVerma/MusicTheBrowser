// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import UIKit

// Fair Music Browser v3 "Sleeve": the field is a round chip on the paper bar. The search input
// explicitly selects the focus ring; the bottom rule only marks the first-run emphasis.
class LocationContainerView: UIView {
  let contentView = UIView()
  private let bottomRule = UIView()

  var isFieldFocused = false {
    didSet { updateBorder() }
  }

  /// Fair Music Browser v2: on first-run Home without the sample song, the empty field is the
  /// next step, so it takes the screen's blue as a 2 pt bottom line (DESIGN 4.1).
  var isPrimaryEmphasis = false {
    didSet {
      guard isPrimaryEmphasis != oldValue else { return }
      updateBorder()
      setNeedsLayout()
    }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    addSubview(contentView)
    addSubview(bottomRule)
    bottomRule.isUserInteractionEnabled = false
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
      (self: LocationContainerView, _: UITraitCollection) in
      self.updateBorder()
    }
    updateBorder()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  private func updateBorder() {
    contentView.layer.borderWidth = isFieldFocused ? 2 : 0
    contentView.layer.borderColor = UIColor(braveSystemName: .textInteractive).cgColor
    bottomRule.backgroundColor = UIColor(
      braveSystemName: isPrimaryEmphasis ? .textInteractive : .dividerStrong
    )
    bottomRule.isHidden = isFieldFocused || !isPrimaryEmphasis
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    contentView.frame = bounds
    contentView.layer.cornerRadius = bounds.height / 2
    contentView.layer.cornerCurve = .continuous
    let ruleHeight: CGFloat = isPrimaryEmphasis ? 2 : 1
    bottomRule.frame = CGRect(
      x: 0,
      y: bounds.height - ruleHeight,
      width: bounds.width,
      height: ruleHeight
    )
  }
}
