// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveShared
import BraveUI
import CoreData
import Data
import DesignSystem
import Playlist
import PlaylistUI
import Shared
import Strings
import SwiftUI
import UIKit
import os.log

// Music Browser: the introduction is onboarding; recent saves are the first result.
// Fair Music Browser v2: Home (DESIGN 4.1). First run shows the idea and one thing to tap; once
// songs are kept it shows them ("Kept lately"). Start tiles run a web search either way.
// Fair Music Browser v3 "Sleeve": paper, ink, New York headings and the terracotta accent.
final class FairHomeSectionProvider: NSObject, NTPObservableSectionProvider, NSFetchedResultsControllerDelegate {
  struct Actions {
    /// Opens Music, playing `item` when there is one.
    var openMusic: (PlaylistItem?) -> Void
    /// Runs the default search engine for the words, or opens the URL.
    var navigate: (String) -> Void
    /// Opens the Language screen ("Showing … · Change").
    var openLanguage: () -> Void
    /// Opens the free sample song's page and plays it.
    var playSample: () -> Void
  }

  var sectionDidChange: (() -> Void)?
  private let items: NSFetchedResultsController<PlaylistItem>
  private let actions: Actions

  init(actions: Actions) {
    self.actions = actions
    items = PlaylistItem.frc()
    items.fetchRequest.sortDescriptors = [NSSortDescriptor(key: "dateAdded", ascending: false)]
    // Four show and the row scrolls to a few more (DESIGN map 8b).
    items.fetchRequest.fetchLimit = 8
    super.init()
    items.delegate = self
    do {
      try items.performFetch()
    } catch {
      Logger.module.error("Could not fetch recent music: \(error.localizedDescription)")
    }
  }

  func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
    sectionDidChange?()
  }

  func registerCells(to collectionView: UICollectionView) {
    collectionView.register(FairHomeCell.self)
  }

  func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { 1 }

  func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
    let cell = collectionView.dequeueReusableCell(for: indexPath) as FairHomeCell
    let recent = Array((items.fetchedObjects ?? []).prefix(8))
    cell.contentConfiguration = UIHostingConfiguration {
      FairHomeView(recent: recent, actions: actions)
    }
    .margins(.all, 0)
    return cell
  }

  func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                      sizeForItemAt indexPath: IndexPath) -> CGSize {
    var size = fittingSizeForCollectionView(collectionView, section: indexPath.section)
    size.height = 200
    return size
  }

  func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                      insetForSectionAt section: Int) -> UIEdgeInsets {
    // No sponsored-image half-screen offset in landscape. Home stays leading-aligned.
    UIEdgeInsets(top: 24, left: 16, bottom: 24, right: 16)
  }
}

private final class FairHomeCell: UICollectionViewCell, CollectionViewReusable {
  override func preferredLayoutAttributesFitting(_ layoutAttributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
    let attributes = layoutAttributes.copy() as! UICollectionViewLayoutAttributes
    attributes.size.height = systemLayoutSizeFitting(
      layoutAttributes.size,
      withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    ).height
    return attributes
  }
}

/// A start tile: a kind of music that runs "<tile> music" on the default search engine. The list
/// is static so a tile whose results can't be kept is one line to drop (DESIGN 4.1b, Q2).
private struct FairStartTile: Identifiable {
  var id: String
  var title: String

  static let all: [FairStartTile] = [
    .init(id: "piano", title: Strings.FairBrowse.homeTilePiano),
    .init(id: "jazz", title: Strings.FairBrowse.homeTileJazz),
    .init(id: "lofi", title: Strings.FairBrowse.homeTileLofi),
    .init(id: "classicalGuitar", title: Strings.FairBrowse.homeTileClassicalGuitar),
    .init(id: "filmScores", title: Strings.FairBrowse.homeTileFilmScores),
    .init(id: "choir", title: Strings.FairBrowse.homeTileChoir),
  ]

  var query: String {
    String(format: Strings.FairBrowse.homeTileQuery, title)
  }
}

private struct FairHomeView: View {
  var recent: [PlaylistItem]
  var actions: FairHomeSectionProvider.Actions

  @ObservedObject private var language = FairLanguageModel.shared
  @State private var dismissedShowingCode: String?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var isFirstRun: Bool { recent.isEmpty }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      showingLine
      if isFirstRun {
        FairHomeIllustration()
          // At AX sizes the drawing narrows to about 80% so the words come sooner.
          .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 72 : 0)
          .padding(.top, 24)
          .padding(.bottom, 40)
      } else {
        keptLately
          .padding(.bottom, 40)
      }
      titleBlock
      if isFirstRun && FairBrowseController.samplePageLive {
        sampleButton
          .padding(.top, 32)
      }
      tiles
        .padding(.top, 32)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .fixedSize(horizontal: false, vertical: true)
  }

  // MARK: Language line

  private var showsLanguageLine: Bool {
    let code = language.shownCode
    return !code.hasPrefix("en") && language.availableCodes.contains(code)
      && dismissedShowingCode != code
      && !UserDefaults.standard.bool(forKey: Self.showingDismissedKey(code))
  }

  private static func showingDismissedKey(_ code: String) -> String {
    "fairMusic.showingDismissed.\(code)"
  }

  /// Kit rule 3: on a non-English phone, say which language shows and offer to change it.
  @ViewBuilder private var showingLine: some View {
    if let note = language.relaunchNote {
      Text(note)
        .fairFont(.helperText01)
        .foregroundStyle(FairSleeveTheme.inkSecondary)
        .padding(.bottom, 16)
    } else if showsLanguageLine {
      HStack(spacing: 8) {
        Button(action: actions.openLanguage) {
          showingText
            .fairFont(.bodyCompact01)
            .frame(minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
        Spacer(minLength: 0)
        Button {
          let code = language.shownCode
          UserDefaults.standard.set(true, forKey: Self.showingDismissedKey(code))
          dismissedShowingCode = code
        } label: {
          Image(systemName: "xmark")
            .foregroundStyle(FairSleeveTheme.inkSecondary)
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.FairBrowse.close)
      }
    }
  }

  /// "Showing Español · Change", with "Change" as the link.
  private var showingText: Text {
    let showing = String(
      format: Strings.FairBrowse.homeShowing,
      FairLanguageModel.endonym(for: language.shownCode)
    )
    let secondary = FairSleeveTheme.inkSecondary
    let link = FairSleeveTheme.accent
    return Text(showing).foregroundStyle(secondary)
      + Text(verbatim: " · ").foregroundStyle(secondary)
      + Text(Strings.FairBrowse.homeShowingChange).foregroundStyle(link)
  }

  // MARK: Kept lately

  private var keptLately: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        Text(Strings.FairBrowse.homeKept)
          .fairSerif(23, relativeTo: .title2)
          .foregroundStyle(FairSleeveTheme.ink)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        Button {
          actions.openMusic(nil)
        } label: {
          HStack(spacing: 4) {
            Text(Strings.FairBrowse.homeAllMusic)
            Image(systemName: "chevron.forward")
              .font(.system(.footnote, weight: .semibold))
              .accessibilityHidden(true)
          }
          .fairFont(.bodyCompact02)
          .foregroundStyle(FairSleeveTheme.accent)
          .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
      }
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(alignment: .top, spacing: 16) {
          ForEach(recent) { item in
            FairKeptLatelyTile(item: item) { actions.openMusic(item) }
          }
        }
      }
    }
  }

  // MARK: Title

  private var titleBlock: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(Strings.FairBrowse.homeOverline)
        .fairFont(.label01)
        .foregroundStyle(FairSleeveTheme.inkSecondary)
      Text(Strings.FairBrowse.homeTitle)
        .fairSerif(34, relativeTo: .largeTitle)
        .foregroundStyle(FairSleeveTheme.ink)
        .accessibilityAddTraits(.isHeader)
        // Page titles cap at 1.6x (DESIGN 3.6).
        .dynamicTypeSize(...DynamicTypeSize.accessibility4)
      if isFirstRun {
        Text(Strings.FairBrowse.homeBody)
          .fairFont(.body02)
          .foregroundStyle(FairSleeveTheme.inkSecondary)
      }
    }
  }

  // MARK: Sample song

  /// First run's one filled button: plays our CC0 sample so "Kept in Music" shows within seconds.
  private var sampleButton: some View {
    Button {
      actions.playSample()
    } label: {
      HStack(spacing: 32) {
        Text(Strings.FairBrowse.homeSample)
          .fairFont(.bodyCompact02)
        Image(systemName: "play.fill")
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 48)
      .foregroundStyle(FairSleeveTheme.paper)
      .background(FairSleeveTheme.ink, in: .capsule)
      .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    // Button labels cap at 2x (DESIGN 3.6).
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
  }

  // MARK: Start tiles

  private var tiles: some View {
    let columns =
      dynamicTypeSize.isAccessibilitySize
      ? [GridItem(.flexible())]
      : [GridItem(.flexible(), spacing: 12), GridItem(.flexible())]
    return VStack(alignment: .leading, spacing: 12) {
      Text(isFirstRun ? Strings.FairBrowse.homeStartFirstRun : Strings.FairBrowse.homeStartReturning)
        .fairSerif(20, relativeTo: .title3)
        .foregroundStyle(FairSleeveTheme.ink)
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
        ForEach(FairStartTile.all) { tile in
          Button {
            actions.navigate(tile.query)
          } label: {
            HStack(spacing: 12) {
              Text(tile.title)
                .fairFont(.bodyCompact02)
                .foregroundStyle(FairSleeveTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
              Image(systemName: "magnifyingglass")
                .foregroundStyle(FairSleeveTheme.inkSecondary)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(FairSleeveTheme.chip, in: .rect(cornerRadius: 14))
            .contentShape(.rect(cornerRadius: 14))
          }
          .buttonStyle(.plain)
          .accessibilityHint(Strings.FairBrowse.homeTileA11yHint)
        }
      }
    }
  }
}

/// A "Kept lately" sleeve: 112 pt, the title on two lines and the name under it (DESIGN 3.4).
private struct FairKeptLatelyTile: View {
  @ObservedObject var item: PlaylistItem
  var onTap: () -> Void

  var body: some View {
    let parts = FairTitle.split(item.name)
    Button(action: onTap) {
      VStack(alignment: .leading, spacing: 4) {
        FairItemSleeve(
          title: parts.title,
          assetURL: URL(string: item.mediaSrc),
          pageURL: URL(string: item.pageSrc)
        )
        .frame(width: 112, height: 112)
        .padding(.bottom, 8)
        Text(parts.title)
          .fairSerif(15, relativeTo: .subheadline)
          .foregroundStyle(FairSleeveTheme.ink)
          .lineLimit(2)
          .truncationMode(.tail)
        if let name = parts.name {
          Text(name)
            .fairFont(.bodyCompact02)
            .foregroundStyle(FairSleeveTheme.inkSecondary)
            .lineLimit(1)
        }
      }
      .frame(width: 112, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
  }
}
