// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import DesignSystem
import Strings
import SwiftUI

// Fair Music Browser v2: the Fair kit's Language screen (kit rule 3, DESIGN 4.7 and map 18).
// "Phone default" first, then every language we ship in its own script. A pick writes the app's
// `AppleLanguages`, the key iOS Settings > Fair Music Browser > Language writes; iOS can't relaunch
// an app, so the row then says to close and reopen it.

@MainActor
final class FairLanguageModel: ObservableObject {
  static let shared = FairLanguageModel()

  private static let appleLanguagesKey = "AppleLanguages"

  /// The language picked this session, waiting for the app to be reopened. `""` is Phone default.
  @Published private(set) var pendingRelaunchCode: String?

  /// Brave's localisations that also carry our strings, so a pick never shows half-English
  /// screens. English is the source and always ships.
  let availableCodes: [String] = {
    let codes = Bundle.main.localizations.filter { code in
      code != "Base"
        && (code.hasPrefix("en")
          || Bundle.module.path(
            forResource: "FairMusic",
            ofType: "strings",
            inDirectory: nil,
            forLocalization: code
          ) != nil)
    }
    return codes.sorted {
      FairLanguageModel.endonym(for: $0).localizedStandardCompare(FairLanguageModel.endonym(for: $1))
        == .orderedAscending
    }
  }()

  /// The app's own override, if any; `nil` follows the phone.
  var appOverrideCode: String? {
    if let pendingRelaunchCode { return pendingRelaunchCode.isEmpty ? nil : pendingRelaunchCode }
    let domain = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
    return (domain?[Self.appleLanguagesKey] as? [String])?.first
  }

  /// The language the app shows now.
  var shownCode: String {
    Bundle.main.preferredLocalizations.first ?? "en"
  }

  func select(_ code: String?) {
    guard code != appOverrideCode else { return }
    if let code {
      UserDefaults.standard.set([code], forKey: Self.appleLanguagesKey)
    } else {
      UserDefaults.standard.removeObject(forKey: Self.appleLanguagesKey)
    }
    pendingRelaunchCode = code ?? ""
  }

  /// The language's own name in its own script, e.g. "Deutsch", "العربية".
  nonisolated static func endonym(for code: String) -> String {
    let locale = Locale(identifier: code)
    let name = locale.localizedString(forIdentifier: code) ?? code
    return name.capitalized(with: locale)
  }

  /// The row's value: "Phone default" or the picked language's endonym.
  var valueTitle: String {
    appOverrideCode.map(Self.endonym(for:)) ?? Strings.FairBrowse.settingsLanguageDefault
  }

  /// "Close and reopen Fair Music Browser to switch to Deutsch." after a pick this session.
  var relaunchNote: String? {
    guard let pendingRelaunchCode else { return nil }
    // Phone default: what the phone's own list picks once the app's override is gone.
    let target =
      pendingRelaunchCode.isEmpty
      ? Bundle.preferredLocalizations(
        from: Bundle.main.localizations,
        forPreferences: UserDefaults.standard.stringArray(forKey: Self.appleLanguagesKey)
      ).first ?? "en"
      : pendingRelaunchCode
    guard target != shownCode else { return nil }
    return String(format: Strings.FairBrowse.settingsLanguageRelaunch, Self.endonym(for: target))
  }
}

struct FairLanguageView: View {
  @ObservedObject var model: FairLanguageModel = .shared
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        row(title: Strings.FairBrowse.settingsLanguageDefault, code: nil)
        ForEach(model.availableCodes, id: \.self) { code in
          FairSettingsDivider()
          row(title: FairLanguageModel.endonym(for: code), code: code)
            .environment(\.locale, Locale(identifier: code))
        }
      }
      .background(Color(braveSystemName: .containerBackground))
      .padding(.top, 16)
    }
    .background(Color(braveSystemName: .pageBackground))
    .navigationTitle(Strings.FairBrowse.settingsLanguage)
    .navigationBarTitleDisplayMode(.inline)
  }

  private func row(title: String, code: String?) -> some View {
    let isSelected = model.appOverrideCode == code
    return Button {
      model.select(code)
      dismiss()
    } label: {
      HStack(spacing: 16) {
        Text(verbatim: title)
          .fairFont(.bodyCompact02)
          .foregroundStyle(Color(braveSystemName: .textPrimary))
          .frame(maxWidth: .infinity, alignment: .leading)
        if isSelected {
          Image(systemName: "checkmark")
            .foregroundStyle(Color(braveSystemName: .textInteractive))
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 48)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
