// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Data
import DesignSystem
import PlaylistUI
import Shared
import Strings
import SwiftUI
import UIKit

// Fair Music Browser v2: the Carbon toast that shows a played song being kept (DESIGN 3.5, 4.2).
// Brave's `Toast`/`ButtonToast` are a single label plus a button, so this is its own view.

/// What the toast says. One toast at a time; a newer one replaces the older.
enum FairKeptToastKind: Equatable {
  /// The song is being copied into Music. `progress` is 0...1 once the download reports it.
  case keeping(PlaylistInfo, progress: Double?)
  case kept(PlaylistInfo)
  /// The site protects its stream (EME), so nothing can be kept.
  case protected(pageTitle: String)
  /// A song played on this page but no item was kept, and the reason isn't known.
  case notKept(pageTitle: String)
  /// The free songs are used up; the song still plays.
  case limit(songTitle: String)
  case failed(PlaylistInfo)

  enum Stripe {
    case neutral, success, warning, danger
  }

  enum Action {
    case unlock, retry
  }

  var title: String {
    switch self {
    case .keeping: return Strings.FairBrowse.toastKeeping
    case .kept: return Strings.FairBrowse.toastKept
    case .protected: return Strings.FairBrowse.toastDRM
    case .notKept: return Strings.FairBrowse.toastNotKept
    case .limit: return Strings.FairBrowse.toastLimit
    case .failed: return Strings.FairBrowse.toastFailed
    }
  }

  /// The second line. `nil` for keeping, whose line is the percentage in mono.
  var line: String? {
    switch self {
    case .keeping: return nil
    case .kept: return Strings.FairBrowse.toastKeptSub
    case .protected: return Strings.FairBrowse.toastDRMSub
    case .notKept: return Strings.FairBrowse.toastNotKeptSub
    case .limit: return Strings.FairBrowse.toastLimitSub
    case .failed: return Strings.FairBrowse.toastFailedSub
    }
  }

  var stripe: Stripe {
    switch self {
    case .kept: return .success
    case .limit: return .warning
    case .failed: return .danger
    case .keeping, .protected, .notKept: return .neutral
    }
  }

  var action: Action? {
    switch self {
    case .limit: return .unlock
    case .failed: return .retry
    case .keeping, .kept, .protected, .notKept: return nil
    }
  }

  /// The song the toast is about, when it is in Music.
  var item: PlaylistInfo? {
    switch self {
    case .keeping(let item, _), .kept(let item), .failed(let item): return item
    case .protected, .notKept, .limit: return nil
    }
  }

  var sleeveTitle: String {
    switch self {
    case .keeping(let item, _), .kept(let item), .failed(let item): return item.name
    case .protected(let title), .notKept(let title), .limit(let title): return title
    }
  }
}

final class FairKeptToastModel: ObservableObject {
  @Published var kind: FairKeptToastKind?
  var onAction: ((FairKeptToastKind.Action, FairKeptToastKind) -> Void)?
  var onTapBody: ((FairKeptToastKind) -> Void)?
}

/// The UIKit host the browser docks 12 pt above the address field.
final class FairKeptToastView: UIView {
  let model: FairKeptToastModel
  private let hostingController: UIHostingController<FairKeptToastBody>
  private var hideTask: Task<Void, Never>?
  private var animator: UIViewPropertyAnimator?
  /// Called once a toast has gone; not when replaced.
  var onDidHide: (() -> Void)?

  override init(frame: CGRect) {
    let model = FairKeptToastModel()
    self.model = model
    hostingController = UIHostingController(rootView: FairKeptToastBody(model: model))
    super.init(frame: frame)
    hostingController.sizingOptions = [.intrinsicContentSize]
    hostingController.view.backgroundColor = .clear
    hostingController.view.translatesAutoresizingMaskIntoConstraints = false
    addSubview(hostingController.view)
    NSLayoutConstraint.activate([
      hostingController.view.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
      hostingController.view.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
      hostingController.view.topAnchor.constraint(equalTo: topAnchor),
      hostingController.view.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
    ])
    directionalLayoutMargins = .init(top: 0, leading: 16, bottom: 0, trailing: 16)
    insetsLayoutMarginsFromSafeArea = true
    isHidden = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError() }

  /// Parents the SwiftUI body so it gets the browser's traits and appearance callbacks.
  func attach(to parent: UIViewController) {
    parent.addChild(hostingController)
    hostingController.didMove(toParent: parent)
  }

  // The 12 pt gap and the margins stay tappable on the page below.
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let view = super.hitTest(point, with: event)
    return view === self ? nil : view
  }

  /// Whether a toast is on screen and not on its way out.
  var isShowing: Bool { !isHidden && !isHiding }
  private var isHiding = false

  /// Shows `kind`, replacing whatever shows, and restarts the timer.
  func show(_ kind: FairKeptToastKind) {
    let previous = isShowing ? model.kind : nil
    model.kind = kind
    // The address field already opens the song. The first-save confirmation
    // is informational only; leave the underlying page tappable.
    if case .kept = kind {
      isUserInteractionEnabled = false
    } else {
      isUserInteractionEnabled = true
    }
    scheduleHide(after: isUserInteractionEnabled ? 5 : 2)
    if previous?.title != kind.title {
      UIAccessibility.post(notification: .announcement, argument: kind.title)
    }
    if previous == nil {
      present()
    }
  }

  /// Updates the keeping percentage without re-announcing or re-animating.
  func updateProgress(_ progress: Double, for itemID: String) {
    guard case .keeping(let item, _) = model.kind, item.tagId == itemID else { return }
    model.kind = .keeping(item, progress: progress)
  }

  func hide(animated: Bool = true) {
    hideTask?.cancel()
    hideTask = nil
    guard isShowing else { return }
    animator?.stopAnimation(true)
    isHiding = true
    let reduceMotion = UIAccessibility.isReduceMotionEnabled
    let content = hostingController.view!
    let finish = { [weak self] in
      guard let self else { return }
      self.isHiding = false
      self.isHidden = true
      content.transform = .identity
      content.alpha = 1
      self.model.kind = nil
      self.onDidHide?()
    }
    guard animated else {
      finish()
      return
    }
    // Carbon exit easing, productive.
    let animator = UIViewPropertyAnimator(
      duration: 0.15,
      controlPoint1: CGPoint(x: 0.2, y: 0),
      controlPoint2: CGPoint(x: 1, y: 0.9)
    ) {
      content.alpha = 0
      if !reduceMotion {
        content.transform = CGAffineTransform(translationX: 0, y: content.bounds.height + 12)
      }
    }
    animator.addCompletion { position in
      if position == .end { finish() }
    }
    self.animator = animator
    animator.startAnimation()
  }

  private func scheduleHide(after seconds: Double) {
    hideTask?.cancel()
    hideTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(seconds))
      guard !Task.isCancelled, let self else { return }
      self.hide()
    }
  }

  private func present() {
    // A toast on its way out is replaced: stop the exit where it is and come back in.
    animator?.stopAnimation(true)
    isHiding = false
    isHidden = false
    superview?.layoutIfNeeded()
    let content = hostingController.view!
    let reduceMotion = UIAccessibility.isReduceMotionEnabled
    content.alpha = 0
    content.transform =
      reduceMotion ? .identity : CGAffineTransform(translationX: 0, y: content.bounds.height + 12)
    // Carbon entrance easing, productive; a cross-fade with Reduce Motion.
    let animator = UIViewPropertyAnimator(
      duration: 0.24,
      controlPoint1: CGPoint(x: 0, y: 0),
      controlPoint2: CGPoint(x: 0.38, y: 0.9)
    ) {
      content.alpha = 1
      content.transform = .identity
    }
    self.animator = animator
    animator.startAnimation()
  }
}

struct FairKeptToastBody: View {
  @ObservedObject var model: FairKeptToastModel

  var body: some View {
    if let kind = model.kind {
      FairKeptToastContent(
        kind: kind,
        onAction: { action in model.onAction?(action, kind) },
        onTapBody: { model.onTapBody?(kind) }
      )
    }
  }
}

private struct FairKeptToastContent: View {
  var kind: FairKeptToastKind
  var onAction: (FairKeptToastKind.Action) -> Void
  var onTapBody: () -> Void

  private var isBodyTappable: Bool {
    if case .kept = kind { return false }
    return kind.item != nil
  }

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      FairToastSleeve(title: kind.sleeveTitle, item: kind.item)
        .frame(width: 40, height: 40)
        .overlay(alignment: .topTrailing) {
          if case .kept = kind {
            FairToastCheckBadge().offset(x: 6, y: -6)
          }
        }
      VStack(alignment: .leading, spacing: 2) {
        Text(kind.title)
          .fairFont(.headingCompact01)
          .foregroundStyle(FairToastColors.text)
          .lineLimit(2)
        if let line = kind.line {
          Text(line)
            .fairFont(.bodyCompact01)
            .foregroundStyle(FairToastColors.textSecondary)
            .lineLimit(2)
        } else if case .keeping(_, let progress) = kind {
          if let progress {
            Text(progress, format: .percent.precision(.fractionLength(0)))
              .font(.system(.subheadline, design: .monospaced))
              .foregroundStyle(FairToastColors.textSecondary)
          }
          FairToastProgressBar(progress: progress ?? 0)
            .padding(.top, 6)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(isBodyTappable ? .isButton : [])
      if let action = kind.action {
        Button {
          onAction(action)
        } label: {
          Text(title(for: action))
            .fairFont(.bodyCompact02)
            .foregroundStyle(FairToastColors.link)
            .frame(minWidth: 48, minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      }
    }
    .padding(.leading, 3 + 12)
    .padding(.trailing, kind.action == nil ? 16 : 8)
    .padding(.vertical, 12)
    .frame(minHeight: 64)
    .background(FairToastColors.background)
    .overlay(alignment: .leading) {
      Rectangle()
        .fill(FairToastColors.stripe(kind.stripe))
        .frame(width: 3)
    }
    .contentShape(.rect)
    .onTapGesture {
      if isBodyTappable { onTapBody() }
    }
    // Fair Music Browser v2: toast text caps at 1.3x (DESIGN 3.6); the sleeve stays 40.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  private func title(for action: FairKeptToastKind.Action) -> String {
    switch action {
    case .unlock: return Strings.FairBrowse.toastUnlock
    case .retry: return Strings.FairBrowse.toastRetry
    }
  }
}

/// The toast's 40 pt sleeve: the page's artwork when Brave can resolve one, else the generated
/// sleeve from the title.
private struct FairToastSleeve: View {
  var title: String
  var item: PlaylistInfo?

  var body: some View {
    FairItemSleeve(
      title: FairTitle.split(title).title,
      assetURL: item.flatMap { URL(string: $0.src) },
      pageURL: item.flatMap { URL(string: $0.pageSrc) }
    )
  }
}

private struct FairToastCheckBadge: View {
  var body: some View {
    ZStack {
      Circle().fill(Color(braveSystemName: .systemfeedbackSuccessIcon))
      Image(systemName: "checkmark")
        .font(.system(size: 9, weight: .bold))
        .foregroundStyle(Color.white)
    }
    .frame(width: 16, height: 16)
    .accessibilityHidden(true)
  }
}

/// A 4 pt neutral bar: keeping is a state, not an action, so it isn't blue (DESIGN 3.1).
private struct FairToastProgressBar: View {
  var progress: Double

  var body: some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Rectangle().fill(FairToastColors.track)
        Rectangle()
          .fill(FairToastColors.text)
          .frame(width: proxy.size.width * min(max(progress, 0), 1))
      }
    }
    .frame(height: 4)
    .accessibilityHidden(true)
  }
}

/// Carbon's inverse tokens: a dark toast on light screens and a light toast in dark mode.
enum FairToastColors {
  private static func dynamic(light: Int, dark: Int) -> Color {
    Color(
      uiColor: UIColor { traits in
        UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
      }
    )
  }

  static let background = dynamic(light: 0x393939, dark: 0xf4f4f4)
  static let text = dynamic(light: 0xffffff, dark: 0x161616)
  static let textSecondary = dynamic(light: 0xc6c6c6, dark: 0x525252)
  static let link = dynamic(light: 0x78a9ff, dark: 0x0f62fe)
  static let track = dynamic(light: 0x6f6f6f, dark: 0xc6c6c6)

  static func stripe(_ stripe: FairKeptToastKind.Stripe) -> Color {
    switch stripe {
    case .neutral: return dynamic(light: 0x8d8d8d, dark: 0x6f6f6f)
    case .success: return Color(braveSystemName: .systemfeedbackSuccessIcon)
    case .warning: return Color(braveSystemName: .systemfeedbackWarningIcon)
    case .danger: return Color(braveSystemName: .systemfeedbackErrorIcon)
    }
  }
}
