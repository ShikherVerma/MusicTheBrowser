// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SpeechRecognition
import UIKit
import Web
import XCTest

@testable import Brave

/// Fair Music Browser: what the address bar shows is one function of its inputs, and laying the bar
/// out never changes it again (fair-qa round 5: B9, the app froze in an endless address-bar layout
/// loop; F19, the lock above the site's name and Reload missing).
@MainActor final class FairAddressBarItemsTests: XCTestCase {
  // The chip's width on a 375, 393 and 440 pt wide iPhone (393: 204 pt in the accessibility tree).
  private let chipWidth375: CGFloat = 186
  private let chipWidth393: CGFloat = 204
  private let chipWidth440: CGFloat = 251

  private func inputs(
    state: SecureContentState = .secure,
    isLoading: Bool = false,
    hasKeptStatus: Bool = false,
    addressWidth: CGFloat,
    barWidth: CGFloat
  ) -> FairAddressBarItems.Inputs {
    FairAddressBarItems.Inputs(
      hasAddress: true,
      securityState: state,
      isHTTPS: state == .secure || state == .unknown,
      isLoading: isLoading,
      hasKeptStatus: hasKeptStatus,
      allowsSecurityWords: true,
      addressWidth: addressWidth,
      barWidth: barWidth,
      leadingInset: 8,
      securitySignWidth: 34,
      securityWordsWidth: 80,
      reloadWidth: 44,
      statusWidth: hasKeptStatus ? 24 : 0
    )
  }

  private func items(_ inputs: FairAddressBarItems.Inputs) -> FairAddressBarItems {
    FairAddressBarItems.make(inputs)
  }

  // "m.youtube.com" is about 110 pt wide, "music.youtube.com" about 140 pt.

  func testLockAndReloadBesideAShortHostAt393And440() {
    for width in [chipWidth393, chipWidth440] {
      let shown = items(inputs(addressWidth: 110, barWidth: width))
      XCTAssertTrue(shown.showsSecuritySign, "lock at \(width)")
      XCTAssertTrue(shown.showsReloadOrStop, "Reload at \(width)")
    }
  }

  func testReloadStepsAsideBeforeTheLockWhenTheHostWouldBeCut() {
    let shown = items(inputs(addressWidth: 110, barWidth: chipWidth375))
    XCTAssertTrue(shown.showsSecuritySign)
    XCTAssertFalse(shown.showsReloadOrStop)
    let long = items(inputs(addressWidth: 140, barWidth: chipWidth393))
    XCTAssertTrue(long.showsSecuritySign)
    XCTAssertFalse(long.showsReloadOrStop)
    let wide = items(inputs(addressWidth: 140, barWidth: chipWidth440))
    XCTAssertTrue(wide.showsSecuritySign)
    XCTAssertTrue(wide.showsReloadOrStop)
  }

  func testTheKeptSignTakesTheLockAndReloadPlaceAtEveryWidth() {
    for width in [chipWidth375, chipWidth393, chipWidth440] {
      let shown = items(inputs(hasKeptStatus: true, addressWidth: 140, barWidth: width))
      XCTAssertFalse(shown.showsSecuritySign, "at \(width)")
      XCTAssertFalse(shown.showsReloadOrStop, "at \(width)")
    }
  }

  func testStopShowsWhileLoadingUnlessTheHostWouldBeCut() {
    let kept = items(
      inputs(isLoading: true, hasKeptStatus: true, addressWidth: 110, barWidth: chipWidth393)
    )
    XCTAssertTrue(kept.showsReloadOrStop, "Stop stays beside the kept sign")
    let shown = items(
      inputs(state: .unknown, isLoading: true, addressWidth: 140, barWidth: chipWidth375)
    )
    XCTAssertFalse(shown.showsReloadOrStop)
    XCTAssertTrue(shown.showsSecuritySign)
  }

  func testAWarningSignAlwaysShowsAndItsWordsStepAsideFirst() {
    let narrow = items(inputs(state: .missingSSL, addressWidth: 120, barWidth: chipWidth393))
    XCTAssertTrue(narrow.showsSecuritySign)
    XCTAssertFalse(narrow.showsSecurityWords)
    XCTAssertFalse(narrow.showsReloadOrStop)
    let roomy = items(inputs(state: .missingSSL, addressWidth: 60, barWidth: chipWidth440))
    XCTAssertTrue(roomy.showsSecuritySign)
    XCTAssertTrue(roomy.showsSecurityWords)
    XCTAssertTrue(roomy.showsReloadOrStop)
    let mixed = items(inputs(state: .mixedContent, addressWidth: 10, barWidth: 400))
    XCTAssertFalse(mixed.showsSecurityWords)
    let cut = items(inputs(state: .invalidCertificate, addressWidth: 400, barWidth: 186))
    XCTAssertTrue(cut.showsSecuritySign)
  }

  func testNothingBesideAnEmptyField() {
    var empty = inputs(addressWidth: 0, barWidth: 300)
    empty.hasAddress = false
    XCTAssertEqual(
      items(empty),
      FairAddressBarItems(showsSecuritySign: false, showsSecurityWords: false, showsReloadOrStop: false)
    )
  }

  // MARK: - The bar itself

  /// Counts the bar's layout passes.
  private final class CountingTabLocationView: TabLocationView {
    var layoutPasses = 0
    override func layoutSubviews() {
      layoutPasses += 1
      super.layoutSubviews()
    }
  }

  private struct PageCase {
    var name: String
    var url: String
    var state: SecureContentState
    var isLoading: Bool
    var playlist: PlaylistURLBarButton.State
  }

  private let pageCases: [PageCase] = [
    .init(name: "results", url: "https://m.youtube.com/results?search_query=adele", state: .secure, isLoading: false, playlist: .none),
    .init(name: "keeping", url: "https://m.youtube.com/watch?v=hLQl3WQQoQ0", state: .secure, isLoading: false, playlist: .keeping(nil)),
    .init(name: "kept", url: "https://music.youtube.com/watch?v=hLQl3WQQoQ0", state: .secure, isLoading: false, playlist: .addedToPlaylist(nil)),
    .init(name: "not kept", url: "https://m.youtube.com/watch?v=hLQl3WQQoQ0", state: .secure, isLoading: false, playlist: .notKept(.unsure)),
    .init(name: "loading kept", url: "https://shikherverma.com/", state: .unknown, isLoading: true, playlist: .addedToPlaylist(nil)),
    .init(name: "loading", url: "https://music.youtube.com/", state: .unknown, isLoading: true, playlist: .none),
    .init(name: "http", url: "http://127.0.0.1:8768/song", state: .missingSSL, isLoading: false, playlist: .addedToPlaylist(nil)),
    .init(name: "new song", url: "https://m.youtube.com/watch?v=YQHsXMglC9A", state: .secure, isLoading: false, playlist: .addToPlaylist),
  ]

  /// Where the bar sits while it slides away: (y offset, alpha, height).
  private let collapsePositions: [(CGFloat, CGFloat, CGFloat)] = [
    (0, 1, 44), (-9, 0.75, 44), (-17, 0.5, 42), (-26, 0.3, 40), (-44, 0, 34),
  ]

  private func makeBar(in window: UIWindow) -> CountingTabLocationView {
    let bar = CountingTabLocationView(
      speechRecognizer: SpeechRecognizer(),
      privateBrowsingManager: PrivateBrowsingManager()
    )
    // `TopToolbarView` hides it (`currentURLBarButton`).
    bar.walletButton.isHidden = true
    window.addSubview(bar)
    return bar
  }

  private func frame(of view: UIView, in bar: UIView) -> CGRect {
    view.convert(view.bounds, to: bar)
  }

  /// What the bar shows and where, after a layout.
  private func snapshot(_ bar: TabLocationView) -> [String] {
    [bar.secureContentStateButton, bar.urlDisplayLabel, bar.reloadButton, bar.playlistButton].map {
      "\($0.isHidden) \(frame(of: $0, in: bar).integral)"
    }
  }

  private func apply(_ page: PageCase, to bar: TabLocationView) {
    bar.url = URL(string: page.url)
    bar.secureContentState = page.state
    bar.loading = page.isLoading
    bar.playlistButtonState = page.playlist
    bar.playlistButton.isHidden = page.playlist == .none
  }

  func testLayingOutTheBarAtManyWidthsAndCollapsePositionsSettles() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 300))
    window.isHidden = false
    let bar = makeBar(in: window)
    let widths = Array(stride(from: CGFloat(140), through: 460, by: 8))
    let textSizes: [UIContentSizeCategory] = [.large, .accessibilityExtraExtraExtraLarge]
    let styles: [UIUserInterfaceStyle] = [.light, .dark]
    var layouts = 0
    for textSize in textSizes {
      for style in styles {
        window.traitOverrides.preferredContentSizeCategory = textSize
        window.traitOverrides.userInterfaceStyle = style
        for page in pageCases {
          apply(page, to: bar)
          // Widths up, then down, as a toolbar would give them.
          for width in widths + widths.reversed() {
            for (y, alpha, height) in collapsePositions {
              bar.frame = CGRect(x: 0, y: 100 + y, width: width, height: height)
              bar.alpha = alpha
              window.layoutIfNeeded()
              let settled = snapshot(bar)
              let passes = bar.layoutPasses
              for _ in 0..<3 {
                bar.setNeedsLayout()
                window.layoutIfNeeded()
              }
              layouts += 1
              let context = "\(page.name) at \(width)x\(height), alpha \(alpha), \(textSize), \(style)"
              // Each forced layout is one pass of the bar: nothing it shows asks for another.
              XCTAssertEqual(bar.layoutPasses - passes, 3, context)
              XCTAssertEqual(snapshot(bar), settled, context)
              assertLockOnTheAddressLine(bar, context)
            }
          }
        }
      }
    }
    XCTAssertGreaterThan(layouts, 3000)
  }

  func testTheSiteNameIsWholeAt375And393And440() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 300))
    window.isHidden = false
    let bar = makeBar(in: window)
    for page in pageCases where page.state != .missingSSL {
      apply(page, to: bar)
      for width in [chipWidth375, chipWidth393, chipWidth440] {
        bar.frame = CGRect(x: 0, y: 100, width: width, height: 44)
        window.layoutIfNeeded()
        let label = bar.urlDisplayLabel
        XCTAssertGreaterThanOrEqual(
          label.frame.width + 0.5,
          label.intrinsicContentSize.width,
          "\(page.name) at \(width): the host is cut, \(snapshot(bar))"
        )
        assertLockOnTheAddressLine(bar, "\(page.name) at \(width)")
      }
    }
  }

  func testF19LockAndReloadBesideTheResultsPageHost() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 300))
    window.isHidden = false
    let bar = makeBar(in: window)
    apply(pageCases[0], to: bar)
    for width in [chipWidth393, chipWidth440] {
      bar.frame = CGRect(x: 0, y: 100, width: width, height: 44)
      window.layoutIfNeeded()
      XCTAssertFalse(bar.secureContentStateButton.isHidden, "lock at \(width)")
      XCTAssertFalse(bar.reloadButton.isHidden, "Reload at \(width)")
      assertLockOnTheAddressLine(bar, "results at \(width)")
    }
  }

  func testTheKeptSignSaysItsWordsToVoiceOver() {
    let button = PlaylistURLBarButton(frame: .zero)
    button.buttonState = .addedToPlaylist(nil)
    XCTAssertEqual(button.accessibilityLabel, FairKeptStatusLabel.Status.kept.title)
    button.buttonState = .notKept(.unsure)
    XCTAssertEqual(button.accessibilityLabel, FairKeptStatusLabel.Status.notKept.title)
    button.buttonState = .keeping(nil)
    XCTAssertEqual(button.accessibilityLabel, FairKeptStatusLabel.Status.keeping.title)
  }

  /// The security sign sits on the address's line, before it.
  private func assertLockOnTheAddressLine(_ bar: TabLocationView, _ context: String) {
    let lock = bar.secureContentStateButton
    guard !lock.isHidden, !bar.urlDisplayLabel.isHidden else { return }
    let lockFrame = frame(of: lock, in: bar)
    let labelFrame = frame(of: bar.urlDisplayLabel, in: bar)
    XCTAssertEqual(lockFrame.midY, labelFrame.midY, accuracy: 1.5, "lock off the line: \(context)")
    XCTAssertLessThanOrEqual(lockFrame.maxX, labelFrame.minX + 0.5, "lock over the host: \(context)")
  }
}
