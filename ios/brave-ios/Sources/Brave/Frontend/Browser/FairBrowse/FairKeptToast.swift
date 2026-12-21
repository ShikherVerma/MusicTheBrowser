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
    directionalLayoutMargins = .init(top: 0, leading: 12, bottom: 0, trailing: 12)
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
    Group {
      if case .kept(let item) = kind {
        keptTicket(item)
      } else {
        message
      }
    }
    .padding(.leading, 10)
    .padding(.trailing, kind.action == nil ? 14 : 6)
    .padding(.vertical, 10)
    .frame(minHeight: 64)
    .background(FairToastColors.background, in: .rect(cornerRadius: 16))
    .overlay {
      RoundedRectangle(cornerRadius: 16).strokeBorder(FairSleeveTheme.line, lineWidth: 1)
    }
    // Fair Music Browser v3: the ticket comes out of the Music record below it.
    .overlay(alignment: .bottomTrailing) {
      FairTicketNotch()
        .fill(FairToastColors.background)
        .frame(width: 20, height: 12)
        .offset(x: -18, y: 11)
        .accessibilityHidden(true)
    }
    .shadow(color: Color(red: 0.24, green: 0.14, blue: 0.06).opacity(0.3), radius: 15, y: 10)
    .contentShape(.rect)
    .onTapGesture {
      if isBodyTappable { onTapBody() }
    }
    // Fair Music Browser v2: toast text caps at 1.3x (DESIGN 3.6); the sleeve stays 44.
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
  }

  /// "KEPT IN MUSIC" over the song's title and artist, beside its sleeve.
  private func keptTicket(_ item: PlaylistInfo) -> some View {
    let parts = FairTitle.split(item.name)
    let songTitle = Text(parts.title)
      .font(.system(size: 18, weight: .medium, design: .serif))
      .foregroundStyle(FairToastColors.text)
    let credit = Text(parts.name.map { " · " + $0 } ?? "")
      .font(.subheadline)
      .foregroundStyle(FairToastColors.textSecondary)
    return HStack(alignment: .center, spacing: 12) {
      FairToastSleeve(title: item.name, item: item)
        .frame(width: 44, height: 44)
      VStack(alignment: .leading, spacing: 1) {
        Text(kind.title.uppercased())
          .font(.system(size: 11, weight: .bold))
          .tracking(1.1)
          .foregroundStyle(FairSleeveTheme.accent)
        Text("\(songTitle)\(credit)")
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
    }
  }

  private var message: some View {
    HStack(alignment: .center, spacing: 12) {
      FairToastSleeve(title: kind.sleeveTitle, item: kind.item)
        .frame(width: 44, height: 44)
      VStack(alignment: .leading, spacing: 2) {
        Text(kind.title)
          .fairFont(.headingCompact01)
          .foregroundStyle(FairToastColors.stripe(kind.stripe))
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

/// Fair Music Browser v3 "Sleeve": the ticket is a raised paper card (walnut in dark) with ink
/// text and the terracotta accent.
enum FairToastColors {
  static let background = FairSleeveTheme.raised
  static let text = FairSleeveTheme.ink
  static let textSecondary = FairSleeveTheme.inkSecondary
  static let link = FairSleeveTheme.accent
  static let track = FairSleeveTheme.line

  /// The title's colour by kind: ink for neutral news, the accent for kept, system colours for
  /// warnings and failures.
  static func stripe(_ stripe: FairKeptToastKind.Stripe) -> Color {
    switch stripe {
    case .neutral: return FairSleeveTheme.ink
    case .success: return FairSleeveTheme.accent
    case .warning: return Color(braveSystemName: .systemfeedbackWarningIcon)
    case .danger: return Color(braveSystemName: .systemfeedbackErrorText)
    }
  }
}

/// The small triangle under the ticket that points at the Music record.
private struct FairTicketNotch: Shape {
  func path(in rect: CGRect) -> Path {
    Path { path in
      path.move(to: CGPoint(x: rect.minX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
      path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
      path.closeSubpath()
    }
  }
}
