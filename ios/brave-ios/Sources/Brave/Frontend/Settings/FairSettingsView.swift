// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveShields
import DesignSystem
import Playlist
import StoreKit
import Strings
import SwiftUI
import UIKit

// Fair Music Browser v2: Settings (DESIGN 4.7, `07-settings.png`). It replaces v1's About-only
// table: the songs you kept, Block ads, Language, Clear web history, More Fair apps and About.
// Carbon: flat rows on layer01, sentence-case headings, and no filled primary on this screen.
struct FairSettingsView: View {
  /// Brave's global Shields settings: Block ads drives their ad and tracker level, and Clear web
  /// history reuses their clear-data section (without the Music cache).
  @ObservedObject var shields: AdvancedShieldsSettings
  var onDone: () -> Void
  var onOpenURL: (URL) -> Void
  var onUnlock: () -> Void

  @ObservedObject private var saves = FairSaveCount.shared
  @ObservedObject private var unlock = FairUnlock.shared
  @ObservedObject private var language = FairLanguageModel.shared
  @State private var didTapRestore = false
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(
    shields: AdvancedShieldsSettings,
    onDone: @escaping () -> Void,
    onOpenURL: @escaping (URL) -> Void,
    onUnlock: @escaping () -> Void
  ) {
    self.shields = shields
    self.onDone = onDone
    self.onOpenURL = onOpenURL
    self.onUnlock = onUnlock
  }

  private static let privacyURL = URL(
    string: "https://shikherverma.com/fairapps/fairmusicbrowser/privacy"
  )!
  private static let licencesURL = URL(string: "brave://credits")!

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          header
          keptBlock
          playingSection
          moreFairSection
          aboutSection
        }
        .padding(.bottom, 32)
      }
      .background(Color(braveSystemName: .pageBackground))
      .navigationBarTitleDisplayMode(.inline)
      .toolbarBackground(Color(braveSystemName: .pageBackground), for: .navigationBar)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button {
            onDone()
          } label: {
            Text(Strings.FairBrowse.settingsDone)
              .fontWeight(.semibold)
              .foregroundStyle(Color(braveSystemName: .textInteractive))
          }
        }
      }
    }
    .task {
      await unlock.loadProduct()
    }
  }

  // MARK: Header

  private var header: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(Strings.FairBrowse.homeOverline)
        .fairFont(.label01)
        .foregroundStyle(Color(braveSystemName: .textSecondary))
      Text(Strings.FairBrowse.settingsTitle)
        .fairFont(.heading05)
        .foregroundStyle(Color(braveSystemName: .textPrimary))
        .accessibilityAddTraits(.isHeader)
        // Page titles cap at 1.6x (DESIGN 3.6).
        .dynamicTypeSize(...DynamicTypeSize.accessibility4)
    }
    .padding(.horizontal, 16)
    .padding(.top, 8)
    .padding(.bottom, 24)
  }

  // MARK: Songs kept

  private var keptBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label(Strings.FairBrowse.settingsKept, systemImage: "music.note.list")
        .fairFont(.heading01)
        .foregroundStyle(Color(braveSystemName: .textPrimary))
      if unlock.isUnlocked {
        FairSettingsNumberText(
          String(format: Strings.FairBrowse.settingsKeptUnlimited, saves.count.formatted())
        )
      } else {
        FairSettingsNumberText(
          String(
            format: Strings.FairBrowse.settingsKeptFree,
            saves.count.formatted(),
            saves.limit.formatted()
          )
        )
        meter
          .padding(.bottom, 8)
        unlockButtons
        if didTapRestore, !unlock.isBusy, let message = unlock.errorMessage {
          Text(message)
            .fairFont(.helperText01)
            .foregroundStyle(Color(braveSystemName: .textSecondary))
        }
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(braveSystemName: .containerBackground))
  }

  /// A 4 pt neutral meter: the count isn't an action, so it isn't blue (DESIGN 3.1).
  private var meter: some View {
    let fraction = min(1, Double(saves.count) / Double(max(saves.limit, 1)))
    return GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Rectangle().fill(Color(braveSystemName: .dividerSubtle))
        Rectangle()
          .fill(Color(braveSystemName: .textPrimary))
          .frame(width: proxy.size.width * fraction)
      }
    }
    .frame(height: 4)
    .accessibilityHidden(true)
  }

  private var unlockTitle: String {
    if let price = unlock.product?.displayPrice {
      return String(format: Strings.FairBrowse.settingsUnlockFor, price)
    }
    return Strings.FairBrowse.settingsUnlock
  }

  private var unlockButtons: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
    return layout {
      // Tertiary (outlined): Settings has no filled primary.
      Button(action: onUnlock) {
        Text(unlockTitle)
          .fairFont(.bodyCompact02)
          .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
          .padding(.horizontal, 16)
          .overlay {
            Rectangle().strokeBorder(Color(braveSystemName: .textInteractive), lineWidth: 1)
          }
      }
      .foregroundStyle(Color(braveSystemName: .textInteractive))
      .disabled(unlock.product == nil && unlock.failure == .storeUnreachable)
      Button {
        didTapRestore = true
        Task { await unlock.restore() }
      } label: {
        Text(Strings.FairBrowse.settingsRestore)
          .fairFont(.bodyCompact02)
          .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
          .padding(.horizontal, 16)
      }
      .foregroundStyle(Color(braveSystemName: .textInteractive))
      .disabled(unlock.isBusy)
    }
    .buttonStyle(.plain)
    // Button labels cap at 2x (DESIGN 3.6).
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
  }

  // MARK: Playing

  private var blockAds: Binding<Bool> {
    Binding(
      get: { shields.adBlockAndTrackingPreventionLevel != .disabled },
      set: { shields.adBlockAndTrackingPreventionLevel = $0 ? .standard : .disabled }
    )
  }

  private var playingSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      FairSettingsSectionHeader(title: Strings.FairBrowse.settingsPlaying)
      VStack(spacing: 0) {
        Toggle(isOn: blockAds) {
          VStack(alignment: .leading, spacing: 2) {
            Text(Strings.FairBrowse.settingsAds)
              .fairFont(.bodyCompact02)
              .foregroundStyle(Color(braveSystemName: .textPrimary))
            Text(Strings.FairBrowse.settingsAdsHelper)
              .fairFont(.helperText01)
              .foregroundStyle(Color(braveSystemName: .textSecondary))
          }
        }
        // Carbon's toggle is green when on.
        .tint(Color(braveSystemName: .systemfeedbackSuccessIcon))
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
        FairSettingsDivider()
        NavigationLink {
          FairLanguageView()
        } label: {
          FairSettingsRow(
            title: Strings.FairBrowse.settingsLanguage,
            value: language.valueTitle,
            note: language.relaunchNote
          )
        }
        .buttonStyle(.plain)
        FairSettingsDivider()
        NavigationLink {
          FairClearWebHistoryView(shields: shields)
        } label: {
          FairSettingsRow(title: Strings.FairBrowse.settingsClearHistory)
        }
        .buttonStyle(.plain)
      }
      .background(Color(braveSystemName: .containerBackground))
    }
  }

  // MARK: More Fair apps

  private var moreFairSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      FairSettingsSectionHeader(title: Strings.FairBrowse.settingsMoreFair)
      VStack(spacing: 0) {
        ForEach(FairCatalog.bundled.settingsApps) { entry in
          FairCatalogRow(entry: entry)
          FairSettingsDivider()
        }
        NavigationLink {
          FairMoreAppsView()
        } label: {
          FairSettingsRow(title: Strings.FairBrowse.settingsSeeAll)
        }
        .buttonStyle(.plain)
      }
      .background(Color(braveSystemName: .containerBackground))
    }
  }

  // MARK: About

  private var version: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? ""
    let build = info?["CFBundleVersion"] as? String ?? ""
    return build.isEmpty ? short : "\(short) (\(build))"
  }

  private var aboutSection: some View {
    VStack(alignment: .leading, spacing: 0) {
      FairSettingsSectionHeader(title: Strings.FairBrowse.settingsAbout)
      VStack(spacing: 0) {
        Button {
          onOpenURL(Self.privacyURL)
        } label: {
          FairSettingsRow(title: Strings.FairBrowse.settingsPrivacy)
        }
        .buttonStyle(.plain)
        FairSettingsDivider()
        // MPL-2.0 Brave and Chromium notices, required.
        Button {
          onOpenURL(Self.licencesURL)
        } label: {
          FairSettingsRow(title: Strings.FairBrowse.settingsLicences)
        }
        .buttonStyle(.plain)
        if !unlock.isUnlocked {
          FairSettingsDivider()
          Button {
            didTapRestore = true
            Task { await unlock.restore() }
          } label: {
            FairSettingsRow(title: Strings.FairBrowse.settingsRestore, showsChevron: false)
          }
          .buttonStyle(.plain)
          .disabled(unlock.isBusy)
        }
        FairSettingsDivider()
        FairSettingsRow(
          title: Strings.FairBrowse.settingsVersion,
          value: version,
          valueIsNumber: true,
          showsChevron: false
        )
      }
      .background(Color(braveSystemName: .containerBackground))
    }
  }
}

/// Brave's clear-data section, minus the Music cache: clearing web history never clears Music.
private struct FairClearWebHistoryView: View {
  @ObservedObject var shields: AdvancedShieldsSettings

  var body: some View {
    Form {
      ClearDataSectionView(settings: shields)
    }
    .navigationTitle(Strings.FairBrowse.settingsClearHistory)
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      shields.clearableSettings.removeAll { $0.id == .playlistCache }
    }
  }
}

/// A sentence-case section heading on the page background (`heading01`).
struct FairSettingsSectionHeader: View {
  var title: String

  var body: some View {
    Text(title)
      .fairFont(.heading01)
      .foregroundStyle(Color(braveSystemName: .textPrimary))
      .accessibilityAddTraits(.isHeader)
      .padding(.horizontal, 16)
      .padding(.top, 32)
      .padding(.bottom, 8)
  }
}

/// A 1 pt row separator, inset from the leading edge.
struct FairSettingsDivider: View {
  var body: some View {
    Rectangle()
      .fill(Color(braveSystemName: .dividerSubtle))
      .frame(height: 1)
      .padding(.leading, 16)
      .accessibilityHidden(true)
  }
}

/// A 48 pt row: title, optional value and chevron. At AX sizes the value moves under the title.
struct FairSettingsRow: View {
  var title: String
  var value: String?
  var valueIsNumber = false
  var note: String?
  var showsChevron = true

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var titleValueLayout: AnyLayout {
    dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
  }

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        titleValueLayout {
          Text(title)
            .fairFont(.bodyCompact02)
            .foregroundStyle(Color(braveSystemName: .textPrimary))
            .frame(maxWidth: .infinity, alignment: .leading)
          if let value {
            Group {
              if valueIsNumber {
                Text(verbatim: value).font(.system(.subheadline, design: .monospaced))
              } else {
                Text(value).fairFont(.bodyCompact02)
              }
            }
            .foregroundStyle(Color(braveSystemName: .textSecondary))
          }
        }
        if let note {
          Text(note)
            .fairFont(.helperText01)
            .foregroundStyle(Color(braveSystemName: .textSecondary))
        }
      }
      if showsChevron {
        Image(systemName: "chevron.forward")
          .foregroundStyle(Color(braveSystemName: .iconSecondary))
          .accessibilityHidden(true)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(minHeight: 48)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}

/// One line with words in sans and only the numbers in mono ("212 of 1,000 free"), DESIGN 3.1.
struct FairSettingsNumberText: View {
  var string: String

  init(_ string: String) {
    self.string = string
  }

  var body: some View {
    Self.runs(in: string).reduce(Text(verbatim: "")) { text, run in
      text
        + Text(verbatim: run.text)
        .font(.system(.subheadline, design: run.isNumber ? .monospaced : .default))
    }
    .foregroundStyle(Color(braveSystemName: .textSecondary))
  }

  /// Digit runs with their inner grouping and decimal marks ("1,000", "1.1") are numbers.
  static func runs(in string: String) -> [(text: String, isNumber: Bool)] {
    let characters = Array(string)
    let marks: Set<Character> = [",", ".", ":", "\u{00A0}", "\u{202F}", "'", "’", "٫", "٬"]
    var runs: [(text: String, isNumber: Bool)] = []
    for index in characters.indices {
      let character = characters[index]
      let isNumber =
        character.isNumber
        || (marks.contains(character) && index > 0 && characters[index - 1].isNumber
          && index + 1 < characters.count && characters[index + 1].isNumber)
      if let last = runs.last, last.isNumber == isNumber {
        runs[runs.count - 1].text.append(character)
      } else {
        runs.append((String(character), isNumber))
      }
    }
    return runs
  }
}
