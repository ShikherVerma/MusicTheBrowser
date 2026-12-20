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
    // The explicit page credit wins over guesses based on punctuation.
    var credit: String?
    if let range = trimmed.range(of: separator, options: .backwards) {
      let title = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      let name = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
      guard !title.isEmpty, !name.isEmpty else { return (trimmed, nil) }
      trimmed = title
      credit = name
    }
    while let range = trimmed.range(
      of: suffixPattern,
      options: [.regularExpression, .caseInsensitive]
    ), range.lowerBound != trimmed.startIndex {
      trimmed = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
    }
    if let credit { return (trimmed, credit) }
    let hyphen = " - "
    if let range = trimmed.range(of: hyphen),
      trimmed.range(of: hyphen, range: range.upperBound..<trimmed.endIndex) == nil
    {
      let name = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      let title = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
      // Older saves may have only a title and a trailing credit line.
      if let suffix = name.range(of: suffixPattern, options: [.regularExpression, .caseInsensitive]),
        suffix.lowerBound != name.startIndex, !title.isEmpty
      {
        return (String(name[..<suffix.lowerBound]), title)
      }
      if !name.isEmpty, !title.isEmpty, name.rangeOfCharacter(from: .decimalDigits) == nil {
        return (title, name)
      }
    }
    return (trimmed, nil)
  }
}
