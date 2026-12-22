// Copyright (c) 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Foundation
import Strings
import SwiftUI

enum ItemCacheState {
  case downloading(percentComplete: Double)
  case completed
  // Fair Music Browser v2: a failed copy (tap retries) and an uncopied song while offline.
  case failed
  case needsInternet
  /// Fair Music Browser: an uncopied song while online; it plays from the internet.
  case notKept
}

struct PlaylistItemView: View {
  var title: String
  var assetURL: URL?
  var pageURL: URL?
  var duration: PlayerModel.ItemDuration
  var isSelected: Bool
  var isPlaying: Bool
  var cacheState: ItemCacheState?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // Fair Music Browser v2: a sleeve, the title (split from its name, DESIGN 3.4) and one meta
  // line with words in sans and numbers in mono. Sizes are never shown. At accessibility sizes
  // the row stacks: a 56 pt sleeve on top, the title wrapping freely below (DESIGN 3.6, 4.3).
  var body: some View {
    let parts = FairTitle.split(title)
    let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
    let rowLayout =
      isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
    rowLayout {
      FairItemSleeve(title: parts.title, assetURL: assetURL, pageURL: pageURL)
        .frame(width: isAccessibilitySize ? 56 : 52, height: isAccessibilitySize ? 56 : 52)
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(parts.title)
            .multilineTextAlignment(.leading)
            .lineLimit(isAccessibilitySize ? nil : 2)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
            .fairSerif(17)
            .foregroundStyle(isSelected ? FairSleeveTheme.accent : FairSleeveTheme.ink)
          metaLine(name: parts.name)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if isSelected {
          LeoPlayingSoundView(isAnimating: isPlaying)
            .frame(width: 16, height: 16)
            .tint(FairSleeveTheme.accent)
        }
        if case .failed = cacheState {
          Image(systemName: "arrow.clockwise")
            .foregroundStyle(Color(braveSystemName: .systemfeedbackErrorText))
            .accessibilityHidden(true)
        }
      }
    }
    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
    .opacity(isNeedsInternet ? 0.4 : 1)
  }

  private var isNeedsInternet: Bool {
    if case .needsInternet = cacheState { return true }
    return false
  }

  private var durationText: String? {
    switch duration {
    case .seconds(let seconds):
      return seconds > 0 ? Duration.seconds(seconds).formatted(.timestamp) : nil
    case .indefinite:
      return Strings.Playlist.liveIndicator
    case .unknown:
      return nil
    }
  }

  private func joined(_ name: String?, _ detail: String?) -> String? {
    switch (name, detail) {
    case (let name?, let detail?): return String(format: Strings.FairMusicUI.rowMeta, name, detail)
    case (let name?, nil): return name
    case (nil, let detail?): return detail
    case (nil, nil): return nil
    }
  }

  @ViewBuilder private func metaLine(name: String?) -> some View {
    switch cacheState {
    case .downloading(let percentComplete):
      let fraction = min(1, max(0, percentComplete))
      HStack(spacing: 12) {
        FairNumberText(
          String(
            format: Strings.FairMusicUI.keeping,
            fraction.formatted(.percent.precision(.fractionLength(0)))
          ),
          token: .bodyCompact01
        )
        .foregroundStyle(FairSleeveTheme.inkSecondary)
        // Keeping is progress, not an action: a neutral bar (DESIGN 3.1).
        Rectangle()
          .fill(Color(braveSystemName: .containerDisabled))
          .overlay(alignment: .leading) {
            Rectangle()
              .fill(Color(braveSystemName: .dividerStrong))
              .frame(width: 96 * fraction)
          }
          .frame(width: 96, height: 4)
          .accessibilityHidden(true)
      }
    case .failed:
      Text(Strings.FairMusicUI.notKeptTryAgain)
        .fairFont(.bodyCompact01)
        .foregroundStyle(Color(braveSystemName: .systemfeedbackErrorText))
    case .needsInternet, .notKept:
      if let line = joined(name, Strings.FairMusicUI.needsInternet) {
        FairNumberText(line, token: .bodyCompact01)
          .foregroundStyle(FairSleeveTheme.inkSecondary)
      }
    case .completed, nil:
      if let line = joined(name, durationText) {
        FairNumberText(line, token: .bodyCompact01)
          .foregroundStyle(FairSleeveTheme.inkSecondary)
      }
    }
  }
}

/// A custom View that displays the `leo.playing.sound` icon but is animatable & customizable
///
/// While `isAnimating` is true, the bars of the icon will continuously randomize and use the `tint`
/// foreground style. If `isAnimating` is false then bars will revert to 10% of total height and
/// greyscale.
struct LeoPlayingSoundView: View {
  var isAnimating: Bool

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var barHeights: SIMD4<Double> = .init(x: 0.1, y: 0.1, z: 0.1, w: 0.1)

  private func randomizeBarHeights() {
    barHeights = .init(
      x: Double.random(in: 0.2...0.45),
      y: Double.random(in: 0.3...1),
      z: Double.random(in: 0.4...0.75),
      w: Double.random(in: 0.5...0.9)
    )
  }

  var body: some View {
    LeoPlayingSoundShape(barHeights: reduceMotion && isAnimating ? .init(0.35, 1, 0.6, 0.8) : barHeights)
      .foregroundStyle(.tint)
      .grayscale(isAnimating ? 0 : 1)
      .animation(.linear(duration: 0.3), value: barHeights)
      .onReceive(
        Timer.publish(every: 0.3, on: .main, in: .default).autoconnect(),
        perform: { _ in
          if reduceMotion || !isAnimating || UIApplication.shared.applicationState == .background { return }
          randomizeBarHeights()
        }
      )
      .onAppear {
        if isAnimating {
          randomizeBarHeights()
        }
      }
      .onChange(of: isAnimating) { _, newValue in
        if newValue {
          randomizeBarHeights()
        } else {
          barHeights = .init(
            x: 0.1,
            y: 0.1,
            z: 0.1,
            w: 0.1
          )
        }
      }
  }

  /// The underlying shape that renders the glyph with varying bar heights
  ///
  /// We use a custom shape so that we can animate the shape using `Animatable`/`animatableData`
  struct LeoPlayingSoundShape: Shape {
    var animatableData:
      AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>
    {
      get { .init(.init(barHeights[0], barHeights[1]), .init(barHeights[2], barHeights[3])) }
      set {
        barHeights = [
          newValue.first.first, newValue.first.second, newValue.second.first,
          newValue.second.second,
        ]
      }
    }

    // SIMD4 only being used here as a 4-value container
    var barHeights: SIMD4<Double> = .init(x: 0.45, y: 1, z: 0.6, w: 0.8)

    func path(in rect: CGRect) -> Path {
      Path { p in
        let separatorWidth = rect.width * 0.12
        let barWidth = rect.width * 0.15
        for i in 0..<4 {
          let height = rect.height * barHeights[i]
          p.addRoundedRect(
            in: .init(
              x: (CGFloat(i) * barWidth) + (CGFloat(i) * separatorWidth),
              y: rect.height - height,
              width: barWidth,
              height: height
            ),
            cornerSize: .init(width: 2, height: 2),
            style: .continuous
          )
        }
      }
    }
  }
}

#if DEBUG
#Preview {
  LazyVStack(spacing: 12) {
    Button {
    } label: {
      PlaylistItemView(
        title: "The Worst Product I've Ever Reviewed... For Now",
        duration: .seconds(1504),
        isSelected: true,
        isPlaying: true
      )
    }
    Button {
    } label: {
      PlaylistItemView(
        title: "1 Hour of Epic Final Fantasy Remixes",
        duration: .seconds(3081),
        isSelected: true,
        isPlaying: false,
        cacheState: .completed
      )
    }
    Button {
    } label: {
      PlaylistItemView(
        title: "Conan O'Brien Needs a Doctor While Eating Spicy Wings | Hot Ones",
        duration: .seconds(1641),
        isSelected: false,
        isPlaying: false,
        cacheState: .downloading(percentComplete: 0.33)
      )
    }
  }
  .padding()
}
#endif
