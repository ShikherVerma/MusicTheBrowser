// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Shared
import SnapKit
import SwiftUI
import UIKit

// Music Browser: retain ToolbarProtocol's UIButton seam, not the old tab-count UI.
// Fair Music Browser v3: the button is the Music record (`FairMusicButton`); a tap opens Music.
class TabsButton: UIButton {
  var browserColors: any BrowserColors = .standard
  private var musicButton: UIView!

  override init(frame: CGRect) {
    super.init(frame: frame)
    isAccessibilityElement = false
    // A UIHostingConfiguration avoids an unparented UIHostingController inside a UIButton.
    musicButton = UIHostingConfiguration {
      FairMusicButton(model: .shared) { [weak self] in
        self?.sendActions(for: .touchUpInside)
      }
    }
    .margins(.all, 0)
    .makeContentView()
    addSubview(musicButton)
    musicButton.snp.makeConstraints {
      $0.edges.equalToSuperview()
    }
    setContentCompressionResistancePriority(.required, for: .horizontal)
    setContentCompressionResistancePriority(.required, for: .vertical)
    setContentHuggingPriority(.required, for: .horizontal)
  }

  override var intrinsicContentSize: CGSize {
    CGSize(width: 56, height: 56)
  }

  // Music Browser: callers still refresh the tab count, but single-tab mode has no badge.
  func updateTabCount(_ count: Int) {}

  @available(*, unavailable)
  required init(coder: NSCoder) { fatalError() }
}
