// Copyright 2021 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveStrings
import Data
import DesignSystem
import Foundation
import SnapKit
import UIKit

class PlaylistURLBarButton: UIButton {
  enum State: Equatable {
    case addToPlaylist
    case addedToPlaylist(PlaylistInfo?)
    // Fair Music Browser v2: the page song is being copied into Music, or wasn't kept.
    case keeping(PlaylistInfo?)
    case notKept(FairNotKeptReason)
    case none
  }

  enum MenuAction {
    case openInPlaylist
    case changeFolders
    case remove
    case undoRemove(originalFolderUUID: String?)
  }

  var menuActionHandler: ((MenuAction) -> Void)?
  // Fair Music Browser v2: "Keeping" / "Kept" / "Not kept" in words, not a Playlist glyph.
  private let fairStatus = FairKeptStatusLabel()

  /// Fair Music Browser: whether the status shows its words beside its sign
  /// (`FairKeptStatusLabel.showsWords`).
  var fairShowsStatusWords: Bool {
    get { fairStatus.showsWords }
    set {
      guard newValue != fairStatus.showsWords else { return }
      fairStatus.showsWords = newValue
      invalidateIntrinsicContentSize()
    }
  }

  /// Fair Music Browser: the room the status's words take, shown or not.
  var fairStatusWordsWidth: CGFloat { fairStatus.wordsWidth }

  private func menuSwappingAction(
    title: String,
    image: UIImage?,
    attributes: UIMenuElement.Attributes = [],
    handler: @escaping () -> UIMenu
  ) -> UIAction {
    return UIAction(
      title: title,
      image: image,
      attributes: attributes.union(.keepsMenuPresented),
      handler: { _ in
        let menu = handler()
        self.menu = menu
      }
    )
  }

  private func defaultMenu(for info: PlaylistInfo?) -> UIMenu {
    return UIMenu(
      title: "",
      image: nil,
      identifier: nil,
      options: [],
      children: [
        UIDeferredMenuElement.uncached { handler in
          let item = info.flatMap { PlaylistItem.getItem(uuid: $0.tagId) }
          handler([
            UIAction(
              title: String.localizedStringWithFormat(
                Strings.PlayList.addedToPlaylistMessage,
                item?.playlistFolder?.title ?? "Playlist"
              ),
              image: UIImage(braveSystemNamed: "leo.check.circle-filled")?.withTintColor(
                .init(braveSystemName: .systemfeedbackSuccessIcon)
              ).withRenderingMode(.alwaysOriginal),
              attributes: .disabled,
              handler: { _ in }
            )
          ])
        },
        UIMenu(
          title: "",
          subtitle: nil,
          image: nil,
          identifier: nil,
          options: .displayInline,
          children: [
            UIAction(
              title: Strings.PlayList.openInPlaylistButtonTitle,
              image: UIImage(braveSystemNamed: "leo.product.playlist"),
              handler: { _ in
                self.menuActionHandler?(.openInPlaylist)
              }
            ),
            UIAction(
              title: Strings.PlayList.changeFoldersButtonTitle,
              image: UIImage(braveSystemNamed: "leo.folder.exchange"),
              handler: { _ in
                self.menuActionHandler?(.changeFolders)
              }
            ),
            menuSwappingAction(
              title: Strings.PlayList.removeActionButtonTitle,
              image: UIImage(braveSystemNamed: "leo.trash"),
              attributes: .destructive,
              handler: {
                // Remove from playlist?
                self.menuActionHandler?(.remove)
                return self.deletedMenu(for: info)
              }
            ),
          ]
        ),
      ]
    )
  }

  private func deletedMenu(for info: PlaylistInfo?) -> UIMenu {
    return UIMenu(
      title: "",
      image: nil,
      identifier: nil,
      options: [],
      children: [
        UIDeferredMenuElement.uncached { handler in
          let item = info.flatMap { PlaylistItem.getItem(uuid: $0.tagId) }
          let folderUUID = item?.playlistFolder?.uuid
          handler([
            UIAction(
              title: String.localizedStringWithFormat(
                Strings.PlayList.removedFromPlaylistMessage,
                item?.playlistFolder?.title ?? "Playlist"
              ),
              image: UIImage(braveSystemNamed: "leo.check.circle-filled")?.withTintColor(
                .init(braveSystemName: .systemfeedbackSuccessIcon)
              ).withRenderingMode(.alwaysOriginal),
              attributes: .disabled,
              handler: { _ in }
            ),
            UIMenu(
              title: "",
              subtitle: nil,
              image: nil,
              identifier: nil,
              options: .displayInline,
              children: [
                self.menuSwappingAction(
                  title: Strings.PlayList.undoRemoveButtonTitle,
                  image: UIImage(braveSystemNamed: "leo.arrow.left"),
                  handler: {
                    // Re-add to playlist
                    self.menuActionHandler?(.undoRemove(originalFolderUUID: folderUUID))
                    return self.defaultMenu(for: info)
                  }
                )
              ]
            ),
          ])
        }
      ]
    )
  }

  var buttonState: State = .none {
    didSet {
      switch buttonState {
      case .addToPlaylist:
        accessibilityLabel = Strings.tabToolbarAddToPlaylistButtonAccessibilityLabel
        setImage(UIImage(sharedNamed: "leo.playlist.bold.add"), for: .normal)
        showsMenuAsPrimaryAction = false
        // Don't hide the menu if we're swapping it to show Undo
        if case .addedToPlaylist = oldValue {
        } else {
          menu = nil
        }
      case .addedToPlaylist, .keeping, .notKept:
        // Fair Music Browser v2: a tap opens Music on the song or explains "Not kept".
        setImage(nil, for: .normal)
        showsMenuAsPrimaryAction = false
        menu = nil
      case .none:
        setImage(nil, for: .normal)
      }
      fairStatus.status = FairKeptStatusLabel.Status(buttonState)
      accessibilityLabel = fairStatus.status?.title ?? accessibilityLabel
      invalidateIntrinsicContentSize()
      updateForTraitCollection()
    }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)

    imageView?.contentMode = .scaleAspectFit
    imageView?.adjustsImageSizeForAccessibilityContentSizeCategory = true
    fairStatus.translatesAutoresizingMaskIntoConstraints = false
    addSubview(fairStatus)
    NSLayoutConstraint.activate([
      fairStatus.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
      fairStatus.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
      fairStatus.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])

    updateForTraitCollection()

    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: Self, _) in
      self.updateForTraitCollection()
    }
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var intrinsicContentSize: CGSize {
    guard fairStatus.status != nil else { return super.intrinsicContentSize }
    let size = fairStatus.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
    return CGSize(width: size.width + 12, height: max(size.height, 44))
  }

  private func updateForTraitCollection() {
    let sizeCategory = traitCollection.toolbarButtonContentSizeCategory
    let pointSize = UIFont.preferredFont(
      forTextStyle: .body,
      compatibleWith: .init(preferredContentSizeCategory: sizeCategory)
    ).pointSize
    if let size = imageView?.image?.size {
      // Scale the PDF the same way an SF symbol would
      let scale =
        (pointSize
          / UIFont.preferredFont(
            forTextStyle: .body,
            compatibleWith: .init(preferredContentSizeCategory: .large)
          ).pointSize)
      imageView?.snp.remakeConstraints {
        $0.width.equalTo(size.width * scale)
        $0.height.equalTo(size.height * scale)
        $0.center.equalToSuperview()
      }
    }
  }
}
