// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation

// Fair Music Browser v2: page titles often end in " – <name>" ("Clair de lune – Debussy").
// Display-only split at the last " – " so the name becomes the secondary line (DESIGN 3.4).
public enum FairTitle {
  public static let separator = " – "

  /// Video-site suffixes that are not part of the song's name.
  static let suffixPattern =
    #"\s*[\(\[](official[^\)\]]*|lyrics?[^\)\]]*|lyric video|audio|video|hd|hq|4k[^\)\]]*|visuali[sz]er|remaster(ed)?[^\)\]]*|[^\)\]]*remaster(ed)?)[\)\]]\s*$"#

  /// Bracketed upload notes anywhere in a title: "(Official HD Video)", "[4K UPGRADE]",
  /// "(Lyrical Video)", "(16D Audio)". "(Live)", "(Acoustic)" and "(feat. …)" stay.
  static let notePattern =
    #"(\s+[-–:])?\s*[\(\[][^\(\)\[\]]*\b(official|lyrics?|lyrical|video|audio|hd|hq|4k|[0-9]+d|visuali[sz]er|remaster(ed)?|mv|clip|full (song|version)|upgrade)\b[^\(\)\[\]]*[\)\]]"#

  /// Promotion with no brackets around a title: "'Butter' Official MV", "Humnava - Full Video",
  /// "Lyrical: Kabhi Kabhi". A bare "Video" or "Audio" may be the song's name and stays.
  static let trailingNotePattern =
    #"\s+[-–:]?\s*((official(\s+music)?|music|full|lyric(al)?)\s+(video|audio|mv|m/v)|mv|m/v)\s*$"#
  static let leadingNotePattern =
    #"^\s*(full\s+(song|video)|lyrical|lyrics?|official\s+(video|audio))\s*:\s*"#

  /// Hashtags ("#viral #song"); a tag needs a letter, so "#1" stays.
  static let hashtagPattern = #"(^|\s)#[\p{L}_][\p{L}\p{N}_]*"#

  /// The title before the last " – " and the name after it; no split means no name.
  /// Fair Music Browser (UX gate 2): video sites use "Artist - Title" (a hyphen, name first), so a
  /// single " - " splits the other way when the part before it has no digits ("Op. 28 - No. 4" stays
  /// whole). Upload notes ("(Official Video)", "| Label | Show", "#viral", emoji) are dropped for
  /// display; the saved name keeps everything.
  public static func split(_ rawTitle: String) -> (title: String, name: String?) {
    var trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    // The explicit page credit wins over guesses based on punctuation.
    var credit: String?
    if let range = trimmed.range(of: separator, options: .backwards) {
      let title = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      let name = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
      guard !title.isEmpty, !name.isEmpty else { return (trimmed, nil) }
      trimmed = title
      credit = cleanCredit(name)
    }
    if credit == nil, let legacy = legacySplit(trimmed) { return legacy }
    trimmed = cleanTitle(trimmed)
    while let range = trimmed.range(
      of: suffixPattern,
      options: [.regularExpression, .caseInsensitive]
    ), range.lowerBound != trimmed.startIndex {
      trimmed = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
    }
    if let credit { return dropRepeatedCredit(credit, from: trimmed) }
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

  /// Older saves may have only a title with its upload note and a trailing credit line:
  /// "A song (Lyric Video) - Artist".
  static func legacySplit(_ text: String) -> (title: String, name: String?)? {
    guard let range = text.range(of: " - "),
      text.range(of: " - ", range: range.upperBound..<text.endIndex) == nil
    else { return nil }
    let song = text[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
    let credit = text[range.upperBound...].trimmingCharacters(in: .whitespaces)
    guard !credit.isEmpty,
      let suffix = song.range(of: suffixPattern, options: [.regularExpression, .caseInsensitive]),
      suffix.lowerBound != song.startIndex
    else { return nil }
    return (String(song[..<suffix.lowerBound]), credit)
  }

  /// Removes upload clutter around the song's name. Returns the input when nothing would remain.
  static func cleanTitle(_ title: String) -> String {
    // Emoji (not digits or ©), joiners, variation selectors and invisible direction marks.
    var scalars = String.UnicodeScalarView()
    for scalar in title.unicodeScalars {
      let properties = scalar.properties
      let isEmoji =
        properties.isEmojiPresentation || (properties.isEmoji && scalar.value > 0x238C)
      if !isEmoji, !properties.isVariationSelector, !properties.isJoinControl,
        !properties.isBidiControl
      {
        scalars.append(scalar)
      }
    }
    var text = String(scalars)
    if text.contains("_") { text = text.replacingOccurrences(of: "_", with: " ") }
    text = text.replacingOccurrences(of: hashtagPattern, with: "", options: .regularExpression)
    // "Song | Film | Singer | Label": the first segment is the song.
    if let bar = text.firstIndex(of: "|") {
      let first = text[..<bar].trimmingCharacters(in: .whitespaces)
      if !first.isEmpty { text = first }
    }
    text = text.replacingOccurrences(
      of: notePattern,
      with: "",
      options: [.regularExpression, .caseInsensitive]
    )
    for pattern in [trailingNotePattern, leadingNotePattern] {
      text = text.replacingOccurrences(
        of: pattern,
        with: "",
        options: [.regularExpression, .caseInsensitive]
      )
    }
    text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? title : text
  }

  /// A channel credit without its distribution suffix: "BobMarleyVEVO" is "Bob Marley",
  /// "Rammstein Official" and "Poets of the Fall (Official)" lose the "Official".
  static func cleanCredit(_ credit: String) -> String {
    var text = credit
    if let range = text.range(of: #"(?<=\p{L})VEVO$"#, options: .regularExpression) {
      text = String(text[..<range.lowerBound])
        .replacingOccurrences(of: #"(?<=\p{Ll})(?=\p{Lu})"#, with: " ", options: .regularExpression)
    }
    text = text.replacingOccurrences(
      of: #"\s+[\(\[]?Official[\)\]]?$|\s*[.·]+$"#,
      with: "",
      options: .regularExpression
    ).trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? credit : text
  }

  /// "Eminem - Without Me" by "Eminem" shows "Without Me" by "Eminem"; "Bob Marley & The
  /// Wailers - Three Little Birds" by "Bob Marley" keeps the fuller credit from the title. A
  /// repeated " – Linkin Park" goes too.
  static func dropRepeatedCredit(_ credit: String, from title: String) -> (title: String, name: String?) {
    func key(_ text: some StringProtocol) -> String {
      text.lowercased().filter { $0.isLetter || $0.isNumber }
    }
    let creditKey = key(credit)
    if title.hasSuffix(separator + credit) {
      return (String(title.dropLast(separator.count + credit.count)), credit)
    }
    if let range = title.range(of: " - "),
      title.range(of: " - ", range: range.upperBound..<title.endIndex) == nil,
      !creditKey.isEmpty
    {
      let artist = title[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
      let song = title[range.upperBound...].trimmingCharacters(in: .whitespaces)
      let joined = [" &", ",", " and ", " x ", " feat", " ft", " ("].contains {
        artist.lowercased().hasPrefix(credit.lowercased() + $0)
      }
      if !song.isEmpty, key(artist) == creditKey || joined { return (song, artist) }
    }
    return (title, credit)
  }
}
