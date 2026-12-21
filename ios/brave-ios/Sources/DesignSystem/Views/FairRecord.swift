// Copyright 2026 The Music Browser Authors. MPL-2.0.

import SwiftUI

// Fair Music Browser v3 "Sleeve": a vinyl record whose centre label is a song's sleeve. It is the
// Music button in Browse, the mini player's thumbnail and the disc behind the covers in Music.
// While `isSpinning` it turns (33⅓ rpm is too fast to read, so one turn takes 4 s); it stops
// where it is when playback stops, and never turns with Reduce Motion.
public struct FairRecord<Label: View>: View {
  public var isSpinning: Bool
  /// The centre label's share of the disc (0.42 for the button, smaller behind covers).
  public var labelScale: CGFloat
  public var label: Label

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var baseAngle: Double = 0
  @State private var spinStart: Date?

  public init(
    isSpinning: Bool = false,
    labelScale: CGFloat = 0.42,
    @ViewBuilder label: () -> Label
  ) {
    self.isSpinning = isSpinning
    self.labelScale = labelScale
    self.label = label()
  }

  private static var degreesPerSecond: Double { 90 }

  private func angle(at date: Date) -> Double {
    guard let spinStart else { return baseAngle }
    return baseAngle + date.timeIntervalSince(spinStart) * Self.degreesPerSecond
  }

  private var spins: Bool { isSpinning && !reduceMotion }

  public var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !spins)) { context in
      disc
        .rotationEffect(.degrees(angle(at: context.date)))
    }
    .aspectRatio(1, contentMode: .fit)
    .onChange(of: spins, initial: true) { _, spins in
      if spins {
        spinStart = spinStart ?? .now
      } else if spinStart != nil {
        baseAngle = angle(at: .now).truncatingRemainder(dividingBy: 360)
        spinStart = nil
      }
    }
    .accessibilityHidden(true)
  }

  private var disc: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      ZStack {
        Circle().fill(Color(red: 0.106, green: 0.090, blue: 0.078))
        // Grooves between the label and the rim, 3 pt apart.
        ForEach(0..<Int(max(1, side / 6)), id: \.self) { ring in
          let radius = side * labelScale / 2 + CGFloat(ring) * 3 + 3
          if radius < side / 2 - 1.5 {
            Circle()
              .stroke(Color.white.opacity(0.06), lineWidth: 0.6)
              .frame(width: radius * 2, height: radius * 2)
          }
        }
        // A sheen that turns with the disc, so the spin reads.
        Circle()
          .fill(
            AngularGradient(
              stops: [
                .init(color: .clear, location: 0),
                .init(color: .white.opacity(0.16), location: 0.14),
                .init(color: .clear, location: 0.22),
                .init(color: .clear, location: 0.57),
                .init(color: .white.opacity(0.11), location: 0.63),
                .init(color: .clear, location: 0.7),
              ],
              center: .center
            )
          )
        label
          .frame(width: side * labelScale, height: side * labelScale)
          .clipShape(Circle())
          .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 1))
        Circle()
          .fill(Color(red: 0.95, green: 0.93, blue: 0.89))
          .frame(width: max(3, side * 0.06), height: max(3, side * 0.06))
      }
      .frame(width: side, height: side)
      .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
  }
}

#if DEBUG
#Preview {
  HStack {
    FairRecord(isSpinning: true) { Color.orange }.frame(width: 58)
    FairRecord { FairSleeve(title: "Wonderboy", subtitle: "Tenacious D") }.frame(width: 120)
  }
  .padding()
  .background(FairSleeveTheme.paper)
}
#endif
