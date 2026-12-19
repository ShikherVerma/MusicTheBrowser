// Copyright 2026 The Music Browser Authors. MPL-2.0.

import DesignSystem
import SwiftUI
import UIKit

// Fair Music Browser v2: one line with words in sans and only the numbers in mono
// ("212 songs · 14 h 2 min", "Chopin · 0:41 / 2:11", "Keeping… 64%"), DESIGN 3.1 and UX r2 #3.
struct FairNumberText: View {
  var string: String
  var token: FairType
  var weight: Font.Weight

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(_ string: String, token: FairType, weight: Font.Weight = .regular) {
    self.string = string
    self.token = token
    self.weight = weight
  }

  var body: some View {
    Text(attributedString)
  }

  private var attributedString: AttributedString {
    // The token's Dynamic Type size, read through the (possibly capped) environment size.
    let traits = UITraitCollection(
      preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize)
    )
    let size = token.uiFont(compatibleWith: traits).pointSize
    var result = AttributedString()
    for run in Self.runs(in: string) {
      var part = AttributedString(run.text)
      part.font = Font.system(
        size: size,
        weight: weight,
        design: run.isNumber ? .monospaced : .default
      )
      result += part
    }
    return result
  }

  /// Characters that join digits into one number: grouping and decimal marks, the time colon.
  private nonisolated static let innerNumberMarks: Set<Character> = [
    ",", ".", ":", "\u{00A0}", "\u{202F}", "'", "’", "٫", "٬",
  ]

  /// Splits `string` into alternating word and number runs. A number is a digit sequence with
  /// its inner marks ("1,000", "2:11"), a trailing percent sign and a leading minus.
  nonisolated static func runs(in string: String) -> [(text: String, isNumber: Bool)] {
    let characters = Array(string)
    var isNumber = characters.map(\.isNumber)
    for index in characters.indices where !isNumber[index] {
      let character = characters[index]
      let previousIsDigit = index > 0 && characters[index - 1].isNumber
      let nextIsDigit = index + 1 < characters.count && characters[index + 1].isNumber
      let previousIsSpaceOrStart = index == 0 || characters[index - 1].isWhitespace
      if innerNumberMarks.contains(character), previousIsDigit, nextIsDigit {
        isNumber[index] = true
      } else if character == "%" || character == "٪", previousIsDigit {
        isNumber[index] = true
      } else if character == "−" || character == "-", nextIsDigit, previousIsSpaceOrStart {
        isNumber[index] = true
      }
    }
    var runs: [(text: String, isNumber: Bool)] = []
    for (character, numeric) in zip(characters, isNumber) {
      if let last = runs.last, last.isNumber == numeric {
        runs[runs.count - 1].text.append(character)
      } else {
        runs.append((String(character), numeric))
      }
    }
    return runs
  }
}
