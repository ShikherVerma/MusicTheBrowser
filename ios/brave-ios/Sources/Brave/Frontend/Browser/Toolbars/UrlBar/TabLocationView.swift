// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import BraveShared
import BraveStrings
import Combine
import DesignSystem
import NaturalLanguage
import Preferences
import Shared
import SnapKit
import SpeechRecognition
import Strings
import UIKit
import Web

protocol TabLocationViewDelegate {
  func tabLocationViewDidTapLocation(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapReaderMode(_ tabLocationView: TabLocationView)
  func tabLocationViewDidBeginDragInteraction(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapPlaylist(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapPlaylistMenuAction(
    _ tabLocationView: TabLocationView,
    action: PlaylistURLBarButton.MenuAction
  )
  func tabLocationViewDidTapTranslateButton(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapReload(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapStop(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapVoiceSearch(_ tabLocationView: TabLocationView)
  func tabLocationViewDidTapWalletButton(_ urlBar: TabLocationView)
  func tabLocationViewDidTapSecureContentState(_ urlBar: TabLocationView)
}

private struct TabLocationViewUX {
  static let spacing: CGFloat = 8
  static let statusIconSize: CGFloat = 18
  static let buttonSize = CGSize(width: 44, height: 34.0)
  // Fair Music Browser v3 "Sleeve": a 2 pt terracotta line on the chip's flat bottom edge.
  static let progressBarHeight: CGFloat = 2
}

class TabLocationView: UIView {
  var delegate: TabLocationViewDelegate?
  let contentView = UIView()
  private var cancellables: Set<AnyCancellable> = []

  var url: URL? {
    didSet {
      updateLeadingItem()
      updateURLBarWithText()
      setNeedsUpdateConstraints()
    }
  }

  var secureContentState: SecureContentState = .unknown {
    didSet {
      updateLeadingItem()
    }
  }

  /// Fair Music Browser v3: a secure page's lock and the reload button step aside while the field
  /// shows the song's kept status, so the host and "✓ Kept" fit a 393 pt wide phone too (Sleeve
  /// A1). Warnings always show, and so does Stop while the page loads.
  var isShowingKeptStatus = false {
    didSet {
      guard isShowingKeptStatus != oldValue else { return }
      updateLeadingItem()
      updateReloadButtonVisibility()
    }
  }

  var loading: Bool = false {
    didSet {
      updateReloadButtonVisibility()
      if loading {
        reloadButton.setImage(UIImage(braveSystemNamed: "leo.close"), for: .normal)
        reloadButton.accessibilityLabel = Strings.tabToolbarStopButtonAccessibilityLabel
      } else {
        reloadButton.setImage(UIImage(braveSystemNamed: "leo.browser.refresh"), for: .normal)
        reloadButton.accessibilityLabel = Strings.tabToolbarReloadButtonAccessibilityLabel
      }
    }
  }

  private var secureContentStateButtonConfiguration: UIButton.Configuration {
    let clampedTraitCollection = traitCollection.clampingSizeCategory(maximum: .accessibilityLarge)
    var configuration = UIButton.Configuration.plain()
    configuration.preferredSymbolConfigurationForImage = .init(
      font: .preferredFont(forTextStyle: .subheadline, compatibleWith: clampedTraitCollection),
      scale: .small
    )
    configuration.buttonSize = .small
    configuration.imagePadding = 4
    // A bit extra on the leading edge for visual spacing
    configuration.contentInsets = .init(top: 0, leading: 0, bottom: 0, trailing: 8)

    let titleFont = UIFont.preferredFont(
      forTextStyle: .subheadline,
      compatibleWith: clampedTraitCollection
    )
    var title = AttributedString(Strings.tabToolbarNotSecureTitle)
    title.font = titleFont
    let titleWidth =
      (Strings.tabToolbarNotSecureTitle as NSString).size(withAttributes: [.font: titleFont]).width
      + configuration.imagePadding

    // Hide the title with mixed content due to a WebKit bug (https://bugs.webkit.org/show_bug.cgi?id=258711)
    // which fails to update `hasOnlySecureContent` even when promoting all http content.
    let isTitleVisible =
      !traitCollection.preferredContentSizeCategory.isAccessibilityCategory && bounds.width > 250
      && secureContentState != .mixedContent && isAddressWholeBeside(securityTitleWidth: titleWidth)

    switch secureContentState {
    case .localhost:
      break
    case .secure:
      configuration.baseForegroundColor = UIColor(braveSystemName: .iconSecondary)
      configuration.image = UIImage(braveSystemNamed: "leo.lock.plain")
    case .invalidCertificate:
      configuration.baseForegroundColor = UIColor(braveSystemName: .systemfeedbackErrorIcon)
      if isTitleVisible {
        configuration.attributedTitle = title
      }
      configuration.image = UIImage(braveSystemNamed: "leo.warning.triangle-filled")
    case .missingSSL, .mixedContent:
      configuration.baseForegroundColor = UIColor(braveSystemName: .textTertiary)
      if isTitleVisible {
        configuration.attributedTitle = title
      }
      configuration.image = UIImage(braveSystemNamed: "leo.warning.triangle-filled")
    case .unknown:
      configuration.baseForegroundColor = UIColor(braveSystemName: .iconDefault)
      configuration.image = UIImage(braveSystemNamed: "leo.info.filled")
    }
    isSecurityTitleShown = configuration.attributedTitle != nil
    return configuration
  }

  /// The reload button's width at the current text size (`updateForTraitCollection`).
  private var reloadButtonWidth: CGFloat = 44

  /// Whether the last security configuration showed the "Not Secure" title beside its icon.
  private var isSecurityTitleShown = false

  /// Fair Music Browser: the "Not Secure" title shows only while the whole address still fits
  /// beside it; otherwise the warning icon shows alone. The room is measured as if the title were
  /// shown, so the answer is the same with the title shown or hidden.
  private func isAddressWholeBeside(securityTitleWidth: CGFloat) -> Bool {
    let roomWithTitle =
      urlLayoutGuide.layoutFrame.width - (isSecurityTitleShown ? 0 : securityTitleWidth)
    return roomWithTitle >= ceil(urlDisplayLabel.intrinsicContentSize.width)
  }

  /// Fair Music Browser: a secure page's lock shows only while the whole address fits beside it
  /// (the same rule as "Not Secure"); otherwise the address keeps its first letters. The room is
  /// measured as if the lock were shown, so the answer is the same with the lock shown or hidden.
  private var isAddressWholeBesideLock: Bool {
    let lockWidth = secureContentStateButton.intrinsicContentSize.width
    let roomWithLock =
      urlLayoutGuide.layoutFrame.width - (secureContentStateButton.isHidden ? lockWidth : 0)
    return roomWithLock >= ceil(urlDisplayLabel.intrinsicContentSize.width)
  }

  /// Fair Music Browser: the kept status shows its words ("Kept", "Not kept") only while the whole
  /// address fits beside them (the same rule as "Not Secure"); otherwise its sign alone, so the
  /// site's name isn't cut. The room is measured as if the words were shown, so the answer is the
  /// same with the words shown or hidden.
  private var isAddressWholeBesideStatusWords: Bool {
    let wordsWidth = playlistButton.fairStatusWordsWidth
    let roomWithWords =
      urlLayoutGuide.layoutFrame.width - (playlistButton.fairShowsStatusWords ? 0 : wordsWidth)
    return roomWithWords >= ceil(urlDisplayLabel.intrinsicContentSize.width)
  }

  /// Fair Music Browser: Reload shows only while the whole address fits beside it (the same rule as
  /// the lock); Stop always shows while the page loads. The room is measured as if Reload were
  /// shown.
  private var isAddressWholeBesideReload: Bool {
    let roomWithReload =
      urlLayoutGuide.layoutFrame.width - (reloadButton.isHidden ? reloadButtonWidth : 0)
    return roomWithReload >= ceil(urlDisplayLabel.intrinsicContentSize.width)
  }

  /// Whether a secure page shows its lock now.
  private var showsSecureLock: Bool {
    if case .secure = secureContentState, url?.scheme == "https", !isShowingKeptStatus {
      return isAddressWholeBesideLock
    }
    return false
  }

  private func updateLeadingItem() {
    // Measured before the items hide: the lock's room depends on whether it shows now.
    let showsLock = showsSecureLock
    // Hide all items
    leadingItemStackView.arrangedSubviews.forEach {
      $0.isHidden = true
    }

    if !secureContentState.shouldDisplayWarning {
      // Consider reader mode
      secureContentStateButton.configuration = secureContentStateButtonConfiguration
      if showsLock {
        secureContentStateButton.isHidden = false
      }
      // Fair Music Browser: the field shows only the lock, the host and the kept status (UX gate 2).
      readerModeButton.isHidden = true

      // Consider brave translate
      translateButton.isHidden = true
      return
    }

    // Display security status
    secureContentStateButton.configuration = secureContentStateButtonConfiguration
    secureContentStateButton.isHidden = false
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  var readerModeState: ReaderModeState {
    get {
      return readerModeButton.readerModeState
    }
    set(newReaderModeState) {
      defer { updateLeadingItem() }
      if newReaderModeState != self.readerModeButton.readerModeState {
        let wasHidden = leadingItemView == nil
        self.readerModeButton.readerModeState = newReaderModeState
        if wasHidden != (newReaderModeState == ReaderModeState.unavailable) {
          UIAccessibility.post(notification: .layoutChanged, argument: nil)
          if !readerModeButton.isHidden {
            // Delay the Reader Mode accessibility announcement briefly to prevent interruptions.
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(2)) {
              UIAccessibility.post(
                notification: .announcement,
                argument: Strings.readerModeAvailableVoiceOverAnnouncement
              )
            }
          }
        }
        UIView.animate(
          withDuration: 0.1,
          animations: { () -> Void in
            self.readerModeButton.alpha = newReaderModeState == .unavailable ? 0 : 1
          }
        )
      }
    }
  }

  var translationState: TranslationState {
    get {
      return translateButton.translateState
    }
    set(state) {
      defer { updateLeadingItem() }
      if state != self.translateButton.translateState {
        let wasHidden = leadingItemView == nil
        self.translateButton.translateState = state
        if wasHidden != (state == .unavailable) {
          UIAccessibility.post(notification: .layoutChanged, argument: nil)
          if !translateButton.isHidden {
            // Delay the Translation Button accessibility announcement briefly to prevent interruptions.
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(2)) {
              UIAccessibility.post(
                notification: .announcement,
                argument: Strings.BraveTranslate.availableVoiceOverAnnouncement
              )
            }
          }
        }
        UIView.animate(
          withDuration: 0.1,
          animations: { () -> Void in
            self.translateButton.alpha = state == .unavailable ? 0 : 1
          }
        )
      }
    }
  }

  lazy var urlDisplayLabel: UILabel = {
    let urlDisplayLabel = DisplayURLLabel()
    // The "Not Secure" title and the lock depend on the room the address gets
    // (`isAddressWholeBeside`, `isAddressWholeBesideLock`).
    urlDisplayLabel.onLayout = { [weak self] in
      guard let self else { return }
      self.secureContentStateButton.setNeedsUpdateConfiguration()
      if !self.secureContentState.shouldDisplayWarning,
        self.secureContentStateButton.isHidden == self.showsSecureLock
      {
        self.updateLeadingItem()
      }
      let showsStatusWords = self.isAddressWholeBesideStatusWords
      if self.playlistButton.fairShowsStatusWords != showsStatusWords {
        self.playlistButton.fairShowsStatusWords = showsStatusWords
      }
      self.updateReloadButtonVisibility()
    }

    // Prevent the field from compressing the toolbar buttons on the 4S in landscape.
    urlDisplayLabel.setContentCompressionResistancePriority(
      UILayoutPriority(rawValue: 250),
      for: .horizontal
    )
    urlDisplayLabel.setContentCompressionResistancePriority(.required, for: .vertical)
    urlDisplayLabel.accessibilityIdentifier = "url"
    urlDisplayLabel.font = .preferredFont(forTextStyle: .body)
    urlDisplayLabel.backgroundColor = .clear
    urlDisplayLabel.clipsToBounds = true
    urlDisplayLabel.lineBreakMode = .byClipping
    urlDisplayLabel.numberOfLines = 1
    return urlDisplayLabel
  }()

  private(set) lazy var readerModeButton = ReaderModeButton(frame: .zero).then {
    $0.addTarget(self, action: #selector(didTapReaderModeButton), for: .touchUpInside)
    $0.isAccessibilityElement = true
    $0.imageView?.contentMode = .scaleAspectFit
    $0.accessibilityLabel = Strings.tabToolbarReaderViewButtonAccessibilityLabel
    $0.accessibilityIdentifier = "TabLocationView.readerModeButton"
  }

  private(set) lazy var playlistButton = PlaylistURLBarButton(frame: .zero).then {
    $0.accessibilityIdentifier = "TabToolbar.playlistButton"
    $0.isAccessibilityElement = true
    $0.buttonState = .none
    $0.tintColor = .white
    $0.addTarget(self, action: #selector(didTapPlaylistButton), for: .touchUpInside)
  }

  private(set) lazy var translateButton = TranslateURLBarButton(frame: .zero).then {
    $0.accessibilityIdentifier = "TabToolbar.translateButton"
    $0.isAccessibilityElement = true
    $0.translateState = .unavailable
    $0.imageView?.contentMode = .scaleAspectFit
    $0.addTarget(self, action: #selector(didTapTranslateButton), for: .touchUpInside)
  }

  private(set) lazy var walletButton = WalletURLBarButton(frame: .zero).then {
    $0.accessibilityIdentifier = "TabToolbar.walletButton"
    $0.isAccessibilityElement = true
    $0.buttonState = .inactive
    $0.addTarget(self, action: #selector(didTapWalletButton), for: .touchUpInside)
  }

  lazy var reloadButton = ToolbarButton().then {
    $0.accessibilityIdentifier = "TabToolbar.stopReloadButton"
    $0.isAccessibilityElement = true
    $0.accessibilityLabel = Strings.tabToolbarReloadButtonAccessibilityLabel
    $0.setImage(UIImage(braveSystemNamed: "leo.browser.refresh", compatibleWith: nil), for: .normal)
    $0.tintColor = UIColor(braveSystemName: .textPrimary)
    $0.addTarget(self, action: #selector(didTapStopReloadButton), for: .touchUpInside)
  }

  private lazy var voiceSearchButton = ToolbarButton().then {
    $0.accessibilityIdentifier = "TabToolbar.voiceSearchButton"
    $0.isAccessibilityElement = true
    $0.accessibilityLabel = Strings.tabToolbarVoiceSearchButtonAccessibilityLabel
    $0.setImage(UIImage(braveSystemNamed: "leo.microphone", compatibleWith: nil), for: .normal)
    $0.tintColor = UIColor(braveSystemName: .textPrimary)
    $0.addTarget(self, action: #selector(didTapVoiceSearchButton), for: .touchUpInside)
  }

  lazy var trailingTabOptionsStackView = UIStackView().then {
    $0.alignment = .center
    $0.insetsLayoutMarginsFromSafeArea = false
  }

  private var speechRecognizer: SpeechRecognizer
  private let privateBrowsingManager: PrivateBrowsingManager

  private let placeholderLabel = UILabel().then {
    // Fair Music Browser v2: "Search for a song or artist".
    $0.text = Strings.FairBrowse.addressPlaceholder
    $0.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    // Prevent placeholder from compressing toolbar buttons in locales with long text.
    $0.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    $0.isHidden = true
    $0.adjustsFontSizeToFitWidth = true
    $0.minimumScaleFactor = 0.5
  }

  // A layout guide defining the available space for the URL itself
  private let urlLayoutGuide = UILayoutGuide().then {
    $0.identifier = "url-layout-guide"
  }

  private let leadingItemStackView = UIStackView().then {
    $0.alignment = .center
    $0.insetsLayoutMarginsFromSafeArea = false
    $0.spacing = 8.0
  }

  private var leadingItemView: UIView? {
    willSet {
      leadingItemView?.removeFromSuperview()
    }
    didSet {
      if let leadingItemView {
        leadingItemStackView.addArrangedSubview(leadingItemView)
      }
    }
  }

  private(set) lazy var secureContentStateButton = UIButton(
    configuration: secureContentStateButtonConfiguration,
    primaryAction: .init(handler: { [weak self] _ in
      guard let self = self else { return }
      self.delegate?.tabLocationViewDidTapSecureContentState(self)
    })
  ).then {
    $0.configurationUpdateHandler = { [unowned self] in
      $0.configuration = secureContentStateButtonConfiguration
    }
    $0.tintAdjustmentMode = .normal
  }

  // Its colour is set in `updateColors()`.
  private(set) lazy var progressBar = GradientProgressBar().then {
    $0.clipsToBounds = false
  }
  /// Insets the load line from the chip's round ends (half its height) so it isn't clipped.
  private var progressBarInsetConstraint: Constraint?
  private var appliedProgressBarInset: CGFloat = 0

  init(speechRecognizer: SpeechRecognizer, privateBrowsingManager: PrivateBrowsingManager) {
    self.speechRecognizer = speechRecognizer
    self.privateBrowsingManager = privateBrowsingManager

    super.init(frame: .zero)

    addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(didTapLocationBar)))

    let leadingItemSubviews: [UIView] = [
      readerModeButton, translateButton, secureContentStateButton,
    ]
    leadingItemSubviews.forEach {
      $0.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
      $0.setContentHuggingPriority(.defaultHigh, for: .horizontal)
      leadingItemStackView.addArrangedSubview($0)
    }

    var trailingOptionSubviews: [UIView] = [walletButton, playlistButton, voiceSearchButton]
    voiceSearchButton.isHidden = !speechRecognizer.isVoiceSearchAvailable
    trailingOptionSubviews.append(contentsOf: [reloadButton])

    trailingOptionSubviews.forEach {
      $0.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
      $0.setContentHuggingPriority(.defaultHigh, for: .horizontal)
      trailingTabOptionsStackView.addArrangedSubview($0)
    }
    walletButton.setContentCompressionResistancePriority(.required, for: .horizontal)
    playlistButton.setContentCompressionResistancePriority(.required, for: .horizontal)

    urlDisplayLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

    addLayoutGuide(urlLayoutGuide)

    addSubview(contentView)
    contentView.addSubview(leadingItemStackView)
    contentView.addSubview(urlDisplayLabel)
    contentView.addSubview(trailingTabOptionsStackView)
    contentView.addSubview(placeholderLabel)
    contentView.addSubview(progressBar)

    contentView.snp.makeConstraints {
      $0.edges.equalToSuperview()
    }

    urlDisplayLabel.snp.makeConstraints {
      $0.center.equalToSuperview().priority(.low)
      $0.leading.greaterThanOrEqualTo(urlLayoutGuide)
      $0.trailing.lessThanOrEqualTo(urlLayoutGuide)
    }

    leadingItemStackView.snp.makeConstraints {
      $0.leading.equalToSuperview().offset(TabLocationViewUX.spacing * 2)
      $0.top.bottom.equalToSuperview()
    }

    trailingTabOptionsStackView.snp.makeConstraints {
      $0.trailing.equalToSuperview()
      $0.top.bottom.equalToSuperview()
    }

    urlLayoutGuide.snp.makeConstraints {
      $0.leading.greaterThanOrEqualTo(TabLocationViewUX.spacing * 2)
      $0.leading.equalTo(leadingItemStackView.snp.trailing).priority(.medium)
      $0.trailing.equalTo(trailingTabOptionsStackView.snp.leading)
      $0.top.bottom.equalTo(self)
    }

    placeholderLabel.snp.makeConstraints {
      $0.top.bottom.equalToSuperview()
      // Needs double spacing to line up
      $0.leading.equalToSuperview().inset(TabLocationViewUX.spacing * 2)
      $0.trailing.lessThanOrEqualTo(trailingTabOptionsStackView.snp.leading)
    }

    progressBar.snp.makeConstraints {
      $0.bottom.equalToSuperview()
      $0.height.equalTo(TabLocationViewUX.progressBarHeight)
      progressBarInsetConstraint = $0.leading.trailing.equalToSuperview().constraint
    }

    privateBrowsingManager.$isPrivateBrowsing
      .removeDuplicates()
      .receive(on: RunLoop.main)
      .sink(receiveValue: { [weak self] _ in
        self?.updateColors()
      })
      .store(in: &cancellables)

    speechRecognizer.objectWillChange
      .receive(on: RunLoop.main)
      .sink { [weak self] in
        self?.updateURLBarWithText()
      }
      .store(in: &cancellables)

    playlistButton.menuActionHandler = { [unowned self] action in
      self.delegate?.tabLocationViewDidTapPlaylistMenuAction(self, action: action)
    }

    updateForTraitCollection()
    updateColors()

    registerForTraitChanges([
      UITraitPreferredContentSizeCategory.self,
      UITraitUserInterfaceStyle.self,
    ]) { (self: Self, _) in
      self.updateForTraitCollection()
      self.updateColors()
    }
  }

  required init(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var accessibilityElements: [Any]? {
    get {
      return [
        urlDisplayLabel, placeholderLabel, readerModeButton, playlistButton, translateButton,
        reloadButton,
      ]
      .filter { !$0.isHidden }
    }
    set {
      super.accessibilityElements = newValue
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()

    secureContentStateButton.setNeedsUpdateConfiguration()
    let progressBarInset = contentView.bounds.height / 2
    if progressBarInset != appliedProgressBarInset {
      appliedProgressBarInset = progressBarInset
      progressBarInsetConstraint?.update(inset: progressBarInset)
    }
  }

  private func updateForTraitCollection() {
    let clampedTraitCollection = traitCollection.clampingSizeCategory(maximum: .accessibilityLarge)
    let toolbarTraitCollection = UITraitCollection(
      preferredContentSizeCategory: traitCollection.toolbarButtonContentSizeCategory
    )
    urlDisplayLabel.font = .preferredFont(
      forTextStyle: .body,
      compatibleWith: clampedTraitCollection
    )
    placeholderLabel.font = urlDisplayLabel.font
    let pointSize = UIFont.preferredFont(
      forTextStyle: .footnote,
      compatibleWith: toolbarTraitCollection
    ).pointSize
    reloadButton.setPreferredSymbolConfiguration(
      .init(pointSize: pointSize, weight: .regular, scale: .large),
      forImageIn: .normal
    )
    voiceSearchButton.setPreferredSymbolConfiguration(
      .init(pointSize: pointSize, weight: .regular, scale: .large),
      forImageIn: .normal
    )
    let width = UIFontMetrics(forTextStyle: .body).scaledValue(
      for: 44,
      compatibleWith: toolbarTraitCollection
    )
    reloadButtonWidth = width
    reloadButton.snp.remakeConstraints {
      $0.width.equalTo(width)
    }
    voiceSearchButton.snp.remakeConstraints {
      $0.width.equalTo(width)
    }
  }

  private func updateReloadButtonVisibility() {
    reloadButton.isHidden =
      url == nil || (!loading && (isShowingKeptStatus || !isAddressWholeBesideReload))
  }

  private func updateColors() {
    let browserColors = privateBrowsingManager.browserColors
    urlDisplayLabel.textColor = browserColors.textPrimary
    placeholderLabel.textColor = browserColors.textTertiary
    let accent = FairSleeveTheme.accentUIColor.resolvedColor(with: traitCollection)
    progressBar.setGradientColors(startColor: accent, endColor: accent)
    readerModeButton.unselectedTintColor = browserColors.iconDefault
    readerModeButton.selectedTintColor = browserColors.iconActive
    translateButton.unselectedTintColor = browserColors.iconDefault
    translateButton.selectedTintColor = browserColors.iconActive

    (urlDisplayLabel as! DisplayURLLabel).clippingFade.gradientLayer.colors = [
      browserColors.containerBackground,
      browserColors.containerBackground.withAlphaComponent(0.0),
    ].map {
      $0.resolvedColor(with: traitCollection).cgColor
    }
    for button in [reloadButton, voiceSearchButton] {
      button.primaryTintColor = browserColors.iconDefault
      button.disabledTintColor = browserColors.iconDisabled
      button.selectedTintColor = browserColors.iconActive
    }
  }

  // We must always set isWebScheme before setting the URLDisplayLabel text (so it will display the clipping fade correctly)
  private func updateURLBarWithText() {
    guard let urlDisplayLabel = urlDisplayLabel as? DisplayURLLabel else { return }

    // Strip `user:pass` from blob URLs
    if var url = url?.strippingBlobURLAuth {
      if let internalURL = InternalURL(url), internalURL.isBasicAuthURL {
        urlDisplayLabel.isLeftToRight = true
        urlDisplayLabel.text = Strings.PageSecurityView.signIntoWebsiteURLBarTitle
      } else {
        // Matches LocationBarModelImpl::GetFormattedURL in Chromium (except for omitHTTP)
        // components/omnibox/browser/location_bar_model_impl.cc
        // TODO: Export omnibox related APIs and use directly

        // If we can't parse the origin and the URL can't be classified via AutoCompleteClassifier
        // the URL is likely a broken deceptive URL. Example: `about:blank#https://apple.com`
        if URLOrigin(url: url).url == nil && URIFixup.getURL(url.absoluteString) == nil {
          if url.scheme == "about" {
            url = URL(string: "about:blank")!
          }
        }

        // Default is to format the FULL url
        var urlString = url.absoluteString

        // For the web schemes, format the origin instead of the full url
        let isWebPage = url.isWebPage(includeDataURIs: false) || url.scheme == "blob"
        if isWebPage, let origin = url.origin.url?.absoluteString {
          urlString = origin
        }

        // Format the url
        urlDisplayLabel.text = URLFormatter.formatURL(
          urlString,
          formatTypes: [
            .omitDefaults, .trimAfterHost, .omitHTTPS, .omitTrivialSubdomains,
          ],
          unescapeOptions: .normal
        )

        // The direction the string will be rendered (this happens regardless of locale!!!)
        // In a LTR environment, Arabic will always render RTL
        // The dominant charset based on unicode's bidirection algorithm
        // with strong L and strong R determines how a string will be rendered
        let isRenderedLeftToRight = url.isRenderedLeftToRight

        // Determine if the URL has BOTH LTR and RTL characters.
        // Very likely a malicious URL, but not always!
        // URLs like: m5155.xn--mgbaiqly6b2eg.xn--ngbc5azd/ are innocent
        let isMixedCharset = !url.isUnidirectional

        var isLTR = isRenderedLeftToRight && !isMixedCharset
        if isMixedCharset {
          // FORCE LTR - ETLD are always the right most portion after the dot.
          // We will force render the URL in LTR mode, so we should force clip on the left (sub-domain).
          // RTL rendered domains will clip from the right side (sub-domain) and the ETLD will be rendered on the left.
          isLTR = true
        }

        urlDisplayLabel.isLeftToRight = !isWebPage || !isLTR
      }
    } else {
      urlDisplayLabel.isLeftToRight = true
      urlDisplayLabel.text = ""
    }

    updateReloadButtonVisibility()
    voiceSearchButton.isHidden = (url != nil) || !speechRecognizer.isVoiceSearchAvailable
    placeholderLabel.isHidden = url != nil
    urlDisplayLabel.isHidden = url == nil
    leadingItemStackView.isHidden = url == nil

    // Fair Music Browser v2: at AX3+ the search hint takes the host's place in the field.
    placeholderLabel.text = fairHintText ?? Strings.FairBrowse.addressPlaceholder
    if fairHintText != nil, url != nil {
      placeholderLabel.isHidden = false
      urlDisplayLabel.isHidden = true
    }
  }

  /// Fair Music Browser v2: "Open a result and press play" in place of the host at AX3+ sizes,
  /// where the hint strip would stack too high (UX r2 #7). `nil` shows the page as usual.
  var fairHintText: String? {
    didSet {
      guard fairHintText != oldValue else { return }
      updateURLBarWithText()
    }
  }

  // MARK: Tap Actions

  @objc func didTapReaderModeButton() {
    delegate?.tabLocationViewDidTapReaderMode(self)
  }

  @objc func didTapPlaylistButton() {
    delegate?.tabLocationViewDidTapPlaylist(self)
  }

  @objc func didTapTranslateButton() {
    delegate?.tabLocationViewDidTapTranslateButton(self)
  }

  @objc func didTapStopReloadButton() {
    if loading {
      delegate?.tabLocationViewDidTapStop(self)
    } else {
      delegate?.tabLocationViewDidTapReload(self)
    }
  }

  @objc func didTapVoiceSearchButton() {
    delegate?.tabLocationViewDidTapVoiceSearch(self)
  }

  @objc func didTapLocationBar(_ recognizer: UITapGestureRecognizer) {
    delegate?.tabLocationViewDidTapLocation(self)
  }

  @objc func didTapWalletButton() {
    delegate?.tabLocationViewDidTapWalletButton(self)
  }
}
