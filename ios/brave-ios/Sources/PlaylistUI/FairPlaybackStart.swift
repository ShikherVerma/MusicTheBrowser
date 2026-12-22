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

  /// The position sent to the Lock Screen for `elapsed` at `rate`. The system drops an update
  /// equal to the last one it got, so a song restarted at 0:00 while it plays (Previous, a seek)
  /// a while after it was sent at 0:00 playing would keep counting from its old position: the
  /// same position at the same rate is sent a millisecond apart.
  static func lockScreenElapsed(
    _ elapsed: TimeInterval,
    rate: Float,
    lastSent: (elapsed: TimeInterval, rate: Float)?
  ) -> TimeInterval {
    guard rate > 0, let lastSent, lastSent.elapsed == elapsed, lastSent.rate == rate else {
      return elapsed
    }
    return elapsed + 0.001
  }
}
