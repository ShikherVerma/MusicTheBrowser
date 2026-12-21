// Copyright 2026 The Music Browser Authors. MPL-2.0.

import CoreData
import Data
import DesignSystem
import Playlist
import Strings
import SwiftUI
import UIKit

// Music Browser: count-only unlock. The browser and existing songs never stop working.
// Fair Music Browser v2: the sheet's hero is your library ending in the song that wasn't kept,
// and it says the reassuring thing first (DESIGN 4.6, `06-unlock-sheet.png`, UX r2 #4).
public struct FairUnlockView: View {
  private let refusedTitle: String?

  /// `refusedTitle` is the raw title of the song the limit just refused, if any.
  public init(refusedTitle: String? = nil) {
    self.refusedTitle = refusedTitle
  }

  public var body: some View {
    FairUnlockSheet(refusedTitle: refusedTitle)
      .environment(\.managedObjectContext, DataController.swiftUIContext)
  }

  /// A UIKit sheet for Browse and Settings, with the 65% and large detents and a grabber.
  @MainActor public static func hostingController(refusedTitle: String? = nil) -> UIViewController {
    let controller = UIHostingController(rootView: FairUnlockView(refusedTitle: refusedTitle))
    if let sheet = controller.sheetPresentationController {
      let isAccessibilitySize = controller.traitCollection.preferredContentSizeCategory
        .isAccessibilityCategory
      sheet.detents =
        isAccessibilitySize
        ? [.large()]
        : [.custom(identifier: .init("fair.unlock")) { $0.maximumDetentValue * 0.65 }, .large()]
      sheet.prefersGrabberVisible = true
    }
    return controller
  }
}

private struct FairUnlockSheet: View {
  var refusedTitle: String?

  @ObservedObject private var unlock = FairUnlock.shared
  @ObservedObject private var saves = FairSaveCount.shared
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var isLoadingPrice = true
  @FetchRequest private var newestItems: FetchedResults<PlaylistItem>

  init(refusedTitle: String?) {
    self.refusedTitle = refusedTitle
    let request = NSFetchRequest<PlaylistItem>(entityName: "PlaylistItem")
    request.sortDescriptors = [NSSortDescriptor(keyPath: \PlaylistItem.dateAdded, ascending: false)]
    request.fetchLimit = 4
    _newestItems = FetchRequest(fetchRequest: request)
  }

  /// The dashed "not kept" sleeve shows once the free songs are used up.
  private var isAtLimit: Bool {
    refusedTitle != nil || saves.count >= saves.limit
  }

  private var refusedDisplayTitle: String? {
    guard let refusedTitle else { return nil }
    let title = FairTitle.split(refusedTitle).title
    return title.isEmpty ? nil : title
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Button(Strings.FairMusicUI.unlockNotNow) { dismiss() }
          .fairFont(.body02)
          .foregroundStyle(Color(braveSystemName: .textInteractive))
          .frame(minHeight: 44)
        Text(Strings.FairMusicUI.unlockOverline)
          .fairFont(.label01)
          .foregroundStyle(Color(braveSystemName: .textSecondary))
          .padding(.top, 20)
        Text(Strings.FairMusicUI.unlockTitle)
          .fairFont(.heading04)
          .foregroundStyle(Color(braveSystemName: .textPrimary))
          .accessibilityAddTraits(.isHeader)
          .padding(.top, 4)
        hero
          .padding(.top, 20)
        FairNumberText(
          String(
            format: Strings.FairMusicUI.unlockCount,
            min(saves.count, saves.limit).formatted(),
            saves.limit.formatted()
          ),
          token: .bodyCompact01
        )
        .foregroundStyle(Color(braveSystemName: .textSecondary))
        .padding(.top, 12)
        if isAtLimit {
          Text(reassurance)
            .fairFont(.body02)
            .foregroundStyle(Color(braveSystemName: .textPrimary))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 20)
        }
        Text(Strings.FairMusicUI.unlockBody)
          .fairFont(.body02)
          .foregroundStyle(Color(braveSystemName: .textSecondary))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 12)
        Text(Strings.FairMusicUI.unlockTerms)
          .fairFont(.bodyCompact01)
          .foregroundStyle(Color(braveSystemName: .textSecondary))
          .padding(.top, 8)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 16)
      .padding(.top, 8)
      .padding(.bottom, 16)
    }
    // The primary stays docked while the content scrolls (DESIGN 4.6, AX5).
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(alignment: .leading, spacing: 8) {
        buyButton
        if let helper = helperText {
          Text(helper.text)
            .fairFont(.helperText01)
            .foregroundStyle(
              helper.isError
                ? Color(braveSystemName: .systemfeedbackErrorText)
                : Color(braveSystemName: .textSecondary)
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        Button(Strings.FairMusicUI.unlockRestore) { Task { await unlock.restore() } }
          .fairFont(.body02)
          .foregroundStyle(Color(braveSystemName: .textInteractive))
          .frame(minHeight: 44)
          .disabled(unlock.isBusy)
      }
      .padding(.horizontal, 16)
      .padding(.top, 12)
      .padding(.bottom, 8)
      .overlay(alignment: .top) { Divider() }
      .background(Color(braveSystemName: .pageBackground))
    }
    .background(Color(braveSystemName: .pageBackground))
    .presentationDetents(
      dynamicTypeSize.isAccessibilitySize ? [.large] : [.fraction(0.65), .large]
    )
    .presentationDragIndicator(.visible)
    .task {
      await unlock.loadProduct()
      isLoadingPrice = false
    }
    .onChange(of: unlock.isUnlocked) { _, unlocked in
      if unlocked { dismiss() }
    }
  }

  // MARK: Hero

  private var hero: some View {
    HStack(alignment: .top, spacing: 8) {
      if newestItems.isEmpty && !isAtLimit {
        FairSleeve(title: Strings.FairMusicUI.musicTitle).frame(width: 72, height: 72)
      }
      ForEach(newestItems) { item in
        FairItemSleeve(
          title: FairTitle.split(item.name).title,
          assetURL: URL(string: item.mediaSrc),
          pageURL: URL(string: item.pageSrc)
        )
        // Fill the four-cover strip in Settings. At the limit reserve the fifth slot.
        .frame(maxWidth: isAtLimit ? 72 : 96)
      }
      if isAtLimit {
        VStack(alignment: .leading, spacing: 4) {
          Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
              Rectangle()
                .strokeBorder(
                  Color(braveSystemName: .dividerStrong),
                  style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])
                )
              Image(systemName: "music.note")
                .font(.system(size: 24))
                .foregroundStyle(Color(braveSystemName: .textSecondary))
            }
          Text(refusedDisplayTitle ?? Strings.FairMusicUI.unlockNotKept)
            .fairFont(.label01)
            .foregroundStyle(Color(braveSystemName: .textSecondary))
            .lineLimit(2)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 72)
        .accessibilityElement(children: .combine)
      }
    }
    .accessibilityElement(children: .contain)
  }

  private var reassurance: String {
    let kept = min(saves.count, saves.limit).formatted()
    if let refusedDisplayTitle {
      return String(format: Strings.FairMusicUI.unlockReassure, kept, refusedDisplayTitle)
    }
    return String(format: Strings.FairMusicUI.unlockReassureNoTitle, kept)
  }

  // MARK: Purchase

  private var buyTitle: String {
    if unlock.isBusy { return Strings.FairMusicUI.unlockBuying }
    if let product = unlock.product {
      return String(format: Strings.FairMusicUI.unlockBuy, product.displayPrice)
    }
    return isLoadingPrice ? Strings.FairMusicUI.unlockLoading : Strings.FairMusicUI.unlockNoPrice
  }

  private var helperText: (text: String, isError: Bool)? {
    switch unlock.failure {
    case .storeUnreachable: return (Strings.FairMusicUI.unlockNoStore, false)
    case .purchaseFailed: return (Strings.FairMusicUI.unlockFailed, true)
    case .purchaseUnverified: return (Strings.FairMusicUI.unlockUnverified, true)
    case .purchasePending: return (Strings.FairMusicUI.unlockPending, false)
    case .nothingToRestore: return (Strings.FairMusicUI.unlockNothing, false)
    case .restoreFailed: return (Strings.FairMusicUI.unlockRestoreFailed, true)
    case nil: return nil
    }
  }

  private var buyButton: some View {
    let isDisabled = isLoadingPrice || unlock.product == nil || unlock.isBusy
    // Purchasing keeps the blue key with a spinner; loading or no price greys it out.
    let isGreyedOut = isDisabled && !unlock.isBusy
    let labelColor = isGreyedOut ? Color(braveSystemName: .textSecondary) : Color.white
    return Button {
      Task { await unlock.purchase() }
    } label: {
      HStack(spacing: 8) {
        Text(buyTitle)
          .fairFont(.bodyCompact02)
          .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        Spacer(minLength: 8)
        if isLoadingPrice || unlock.isBusy {
          ProgressView()
            .progressViewStyle(.circular)
            .tint(labelColor)
        } else if unlock.product != nil {
          Image(systemName: "lock.open")
            .accessibilityHidden(true)
        }
      }
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
      .foregroundStyle(labelColor)
      .background(
        isGreyedOut
          ? Color(braveSystemName: .buttonDisabled) : Color(braveSystemName: .buttonBackground)
      )
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(isDisabled)
  }
}
