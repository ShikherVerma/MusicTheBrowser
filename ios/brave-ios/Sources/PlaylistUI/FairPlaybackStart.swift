// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation

/// Fair Music Browser: where a song starts, as in any music player. Next, Previous, the end of a
/// song, a tap in Music, a mix, Up next, Shuffle, Play all, repeat, the Lock Screen, headphones
/// and CarPlay all start the song at 0:00. Only the song that was open when the app closed
/// continues where it was after a relaunch; pausing, backgrounding and interruptions never reload
/// the song, and a mid-song cache refresh passes its own position. Brave's "resume where left
/// off" setting and the offsets saved for other songs are not used.
enum FairPlaybackStart {
  /// Past this, Previous goes back to the start of the current song.
  static let previousRestartThreshold: TimeInterval = 3

  enum PreviousAction: Equatable {
    case restartCurrent
    case previousItem
  }

  static func previousAction(currentTime: TimeInterval, isFirstInQueue: Bool) -> PreviousAction {
    if isFirstInQueue || currentTime > previousRestartThreshold {
      return .restartCurrent
    }
    return .previousItem
  }

  /// The position the last played song continues from after a relaunch.
  static func relaunchOffset(_ savedOffset: TimeInterval) -> TimeInterval? {
    savedOffset.isFinite && savedOffset > 0 ? savedOffset : nil
  }

  /// What the Lock Screen was last sent: its position and rate at `date`.
  typealias LockScreenPosition = (elapsed: TimeInterval, rate: Float, date: Date)

  /// The position sent to the Lock Screen for `elapsed` at `rate`. The system drops an update
  /// whose position is within about 0.01 s of the last one at the same rate, however long ago
  /// that was: a song restarted at 0:00 while it plays (Previous, a seek) a while after it was
  /// sent at 0:00 would keep counting from its old position. When the Lock Screen would be more
  /// than a second off, the position goes 0.05 s past the last one, so the update is taken.
  static func lockScreenElapsed(
    _ elapsed: TimeInterval,
    rate: Float,
    lastSent: LockScreenPosition?,
    now: Date = .now
  ) -> TimeInterval {
    let step = 0.05
    guard rate > 0, let lastSent, lastSent.rate == rate, abs(elapsed - lastSent.elapsed) < step
    else { return elapsed }
    let shown = lastSent.elapsed + Double(rate) * now.timeIntervalSince(lastSent.date)
    return shown - elapsed > 1 ? lastSent.elapsed + step : elapsed
  }
}
