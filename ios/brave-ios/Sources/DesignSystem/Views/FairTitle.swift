// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation

// Fair Music Browser v2: page titles often end in " – <name>" ("Clair de lune – Debussy").
// Display-only split at the last " – " so the name becomes the secondary line (DESIGN 3.4).
public enum FairTitle {
  public static let separator = " – "

  /// The title before the last " – " and the name after it; no split means no name.
  public static func split(_ rawTitle: String) -> (title: String, name: String?) {
    let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let range = trimmed.range(of: separator, options: .backwards) else {
      return (trimmed, nil)
    }
    let title = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
    let name = trimmed[range.upperBound...].trimmingCharacters(in: .whitespaces)
    guard !title.isEmpty, !name.isEmpty else { return (trimmed, nil) }
    return (title, name)
  }
}
