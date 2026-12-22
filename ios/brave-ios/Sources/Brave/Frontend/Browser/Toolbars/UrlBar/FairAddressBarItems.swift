// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import Web

/// Fair Music Browser: which items the address bar shows beside the site's name.
///
/// One function of the inputs only: the page's state, the address text's width and the bar's
/// width. `TabLocationView` runs it when one of them changes, never from what it measures after a
/// layout pass. Rules that measured the laid-out bar showed or hid items, which changed that
/// measure, and fed each other into an endless layout loop (fair-qa round 5, B9).
///
/// Fixed rules: the kept status is its sign alone (`FairKeptStatusLabel`); a secure page's lock
/// and Reload step aside while the kept status shows (Sleeve A1), Stop doesn't; a warning sign
/// always shows. Then, while the whole address wouldn't fit, items step aside in this order: the
/// "Not Secure" words, Reload or Stop, the lock (or the info sign while the security state is
/// unknown).
struct FairAddressBarItems: Equatable {
  /// The lock, the info sign while the security state is unknown, or a warning sign.
  var showsSecuritySign: Bool
  /// "Not Secure" beside the warning sign.
  var showsSecurityWords: Bool
  /// Reload, or Stop while the page loads.
  var showsReloadOrStop: Bool

  struct Inputs: Equatable {
    var hasAddress: Bool
    var securityState: SecureContentState
    var isHTTPS: Bool
    var isLoading: Bool
    var hasKeptStatus: Bool
    /// "Not Secure" may show at this text size (not at the accessibility sizes).
    var allowsSecurityWords: Bool
    /// The address text's width at the field's font.
    var addressWidth: CGFloat
    /// The bar's own width, given by the toolbar.
    var barWidth: CGFloat
    /// The fixed room before the leading item.
    var leadingInset: CGFloat
    var securitySignWidth: CGFloat
    var securityWordsWidth: CGFloat
    var reloadWidth: CGFloat
    /// The kept status's button, 0 while it doesn't show.
    var statusWidth: CGFloat
  }

  static func make(_ inputs: Inputs) -> FairAddressBarItems {
    guard inputs.hasAddress else {
      return FairAddressBarItems(
        showsSecuritySign: false,
        showsSecurityWords: false,
        showsReloadOrStop: false
      )
    }
    let isWarning: Bool
    switch inputs.securityState {
    case .invalidCertificate, .missingSSL, .mixedContent: isWarning = true
    case .unknown, .secure, .localhost: isWarning = false
    }
    let showsLock = inputs.securityState == .secure && inputs.isHTTPS && !inputs.hasKeptStatus
    var items = FairAddressBarItems(
      showsSecuritySign: isWarning || inputs.securityState == .unknown || showsLock,
      // Not with mixed content: WebKit can fail to update `hasOnlySecureContent` even when all
      // http content was promoted (https://bugs.webkit.org/show_bug.cgi?id=258711).
      showsSecurityWords: isWarning && inputs.securityState != .mixedContent
        && inputs.allowsSecurityWords,
      showsReloadOrStop: inputs.isLoading || !inputs.hasKeptStatus
    )
    if !items.fitsAddress(inputs) {
      items.showsSecurityWords = false
    }
    if !items.fitsAddress(inputs) {
      items.showsReloadOrStop = false
    }
    if !items.fitsAddress(inputs), !isWarning {
      items.showsSecuritySign = false
    }
    return items
  }

  /// Whether the whole address fits beside these items.
  private func fitsAddress(_ inputs: Inputs) -> Bool {
    var room = inputs.barWidth - inputs.leadingInset - inputs.statusWidth
    if showsSecuritySign { room -= inputs.securitySignWidth }
    if showsSecurityWords { room -= inputs.securityWordsWidth }
    if showsReloadOrStop { room -= inputs.reloadWidth }
    return room >= inputs.addressWidth
  }
}
