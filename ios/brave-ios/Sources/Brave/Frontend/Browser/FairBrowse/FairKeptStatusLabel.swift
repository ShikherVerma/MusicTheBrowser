// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Strings
import UIKit

// Fair Music Browser v2: the address field's lasting record of the page's song, in the slot
// before reload (DESIGN 3.5, `09-states.png`): a neutral ring while keeping, a check when kept, or
// a slashed circle when not kept. The sign shows alone at every width, so the site's name keeps
// its room (fair-qa round 5); the button's accessibility label says "Keeping", "Kept" or
// "Not kept".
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

  private let ring = UIActivityIndicatorView(style: .medium)
  private let glyph = UIImageView()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isAccessibilityElement = false

    ring.hidesWhenStopped = true
    ring.color = UIColor(braveSystemName: .textSecondary)
    glyph.contentMode = .scaleAspectFit

    let stack = UIStackView(arrangedSubviews: [ring, glyph])
    stack.axis = .horizontal
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor),
      stack.topAnchor.constraint(equalTo: topAnchor),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor),
      glyph.widthAnchor.constraint(equalToConstant: 16),
      glyph.heightAnchor.constraint(equalToConstant: 16),
      // As wide as the glyph, so the address doesn't move when keeping ends.
      ring.widthAnchor.constraint(equalToConstant: 16),
      ring.heightAnchor.constraint(equalToConstant: 16),
    ])

    update()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  private func update() {
    isHidden = status == nil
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
