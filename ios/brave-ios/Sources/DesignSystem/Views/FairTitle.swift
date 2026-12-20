// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation

// Fair Music Browser v2: page titles often end in " – <name>" ("Clair de lune – Debussy").
// Display-only split at the last " – " so the name becomes the secondary line (DESIGN 3.4).
public enum FairTitle {
  public static let separator = " – "

  /// Video-site suffixes that are not part of the song's name.
  static let suffixPattern =
    #"\s*[\(\[](official[^\)\]]*|lyrics?[^\)\]]*|lyric video|audio|video|hd|hq|4k[^\)\]]*|visuali[sz]er|remaster(ed)?[^\)\]]*|[^\)\]]*remaster(ed)?)[\)\]]\s*$"#

  /// The title before the last " – " and the name after it; no split means no name.
  /// Fair Music Browser (UX gate 2): video sites use "Artist - Title" (a hyphen, name first), so a
  /// single " - " splits the other way when the part before it has no digits ("Op. 28 - No. 4" stays
  /// whole). Trailing "(Official Video)", "(Lyrics)", "(4K Remaster)"… are dropped for display.
  public static func split(_ rawTitle: String) -> (title: String, name: String?) {
    var trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    // Some labels put the performer after a video credit, not before the song.
    // Do not reverse ordinary artist-first titles that contain a hyphen.
    if let credit = trimmed.range(of: #"\s+[\(\[](?i:official|lyrical|music video|lyrics)[^\)\]]*[\)\]] - "#, options: .regularExpression) {
      let song = trimmed[..<credit.lowerBound].trimmingCharacters(in: .whitespaces)
      let credits = trimmed[credit.upperBound...].components(separatedBy: " | ")
      let performer = credits.first == "Unplugged" ? credits.dropFirst().first : credits.first
      if let performer, !performer.isEmpty, !song.isEmpty { return (song, performer) }
    }
    while let range = trimmed.range(
      of: suffixPattern,
      options: [.regularExpression, .caseInsensitive]
    ), range.lowerBound != trimmed.startIndex {
      trimmed = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
    }
    if let range = trimmed.range(of: separator, options: .backwards) {
      let title = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      let name = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
      guard !title.isEmpty, !name.isEmpty else { return (trimmed, nil) }
      return (title, name)
    }
    let hyphen = " - "
    if let range = trimmed.range(of: hyphen),
      trimmed.range(of: hyphen, range: range.upperBound..<trimmed.endIndex) == nil
    {
      let name = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      let title = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
      if !name.isEmpty, !title.isEmpty, name.rangeOfCharacter(from: .decimalDigits) == nil {
        return (title, name)
      }
    }
    return (trimmed, nil)
  }
}
