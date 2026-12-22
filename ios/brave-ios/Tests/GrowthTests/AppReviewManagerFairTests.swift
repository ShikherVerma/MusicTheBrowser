// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Preferences
import UIKit
import XCTest

@testable import Growth

/// Fair Music Browser: Brave's rating request never shows, however often the app was opened (1.0.1 (9) showed its
/// developer alert "Show App Rating" from the 15th open on). The app's own ask is `FairReviewPrompt`.
@MainActor
final class AppReviewManagerFairTests: XCTestCase {
  private final class PresentingController: UIViewController {
    var presented: [UIViewController] = []
    override func present(
      _ viewControllerToPresent: UIViewController,
      animated flag: Bool,
      completion: (() -> Void)? = nil
    ) {
      presented.append(viewControllerToPresent)
    }
  }

  override func setUp() async throws {
    resetReviewPreferences()
  }

  override func tearDown() async throws {
    resetReviewPreferences()
  }

  private func resetReviewPreferences() {
    Preferences.Review.launchCount.reset()
    Preferences.Review.threshold.reset()
    Preferences.Review.lastReviewDate.reset()
  }

  func testNothingShowsPastEveryLaunchThreshold() {
    let controller = PresentingController()
    for threshold in [
      AppReviewManager.Constants.firstThreshold, AppReviewManager.Constants.secondThreshold,
      AppReviewManager.Constants.lastThreshold,
    ] {
      Preferences.Review.threshold.value = threshold
      Preferences.Review.launchCount.value = threshold + 1
      Preferences.Review.lastReviewDate.value = nil
      for logicType in AppReviewManager.AppReviewLogicType.allCases {
        AppReviewManager.shared.handleAppReview(for: logicType, using: controller)
      }
      XCTAssertTrue(controller.presented.isEmpty)
      // Brave notes the date when it asks: no date, so Apple's sheet wasn't asked for either.
      XCTAssertNil(Preferences.Review.lastReviewDate.value)
    }
  }
}
