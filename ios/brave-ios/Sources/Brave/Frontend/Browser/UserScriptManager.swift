// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import BraveWallet
import Data
import Preferences
import Shared
import Web
import WebKit
import os.log

private class ScriptLoader: TabContentScriptLoader {}

class UserScriptManager {
  static let shared = UserScriptManager()

  static let securityToken = ScriptLoader.uniqueID
  static let walletSolanaNameSpace = "W\(ScriptLoader.uniqueID)"

  private var alwaysEnabledScripts: [ScriptType] {
    var scripts: [ScriptType] = [
      .faviconFetcher,
      .nightMode,
    ]

    if Preferences.UserScript.playlist.value {
      scripts.append(.playlist)
    }

    if Preferences.UserScript.youtubeQuality.value {
      scripts.append(.youtubeQuality)
    }

    // Fair Music Browser: 2.5.19. The Leo page script is never injected.

    return scripts
  }

  /// Scripts that are loaded after `staticScripts`
  private let dynamicScripts: [ScriptType: WKUserScript] = {
    ScriptType.allCases.reduce(into: [:]) { $0[$1] = $1.script }
  }()

  /// Scripts that are web-packed and should be loaded after `baseScripts` but before `dynamicScripts`
  private let staticScripts: [WKUserScript] = {
    return [
      (WKUserScriptInjectionTime.atDocumentStart, mainFrameOnly: false, sandboxed: false),
      (WKUserScriptInjectionTime.atDocumentEnd, mainFrameOnly: false, sandboxed: false),
      (WKUserScriptInjectionTime.atDocumentStart, mainFrameOnly: false, sandboxed: true),
      (WKUserScriptInjectionTime.atDocumentEnd, mainFrameOnly: false, sandboxed: true),
      (WKUserScriptInjectionTime.atDocumentStart, mainFrameOnly: true, sandboxed: false),
      (WKUserScriptInjectionTime.atDocumentEnd, mainFrameOnly: true, sandboxed: false),
      (WKUserScriptInjectionTime.atDocumentStart, mainFrameOnly: true, sandboxed: true),
      (WKUserScriptInjectionTime.atDocumentEnd, mainFrameOnly: true, sandboxed: true),
    ].compactMap { (injectionTime, mainFrameOnly, sandboxed) in

      let name =
        (mainFrameOnly ? "MainFrame" : "AllFrames") + "AtDocument"
        + (injectionTime == .atDocumentStart ? "Start" : "End") + (sandboxed ? "Sandboxed" : "")

      if let source = ScriptLoader.loadUserScript(named: name) {
        let wrappedSource =
          "(function() { const SECURITY_TOKEN = '\(UserScriptManager.securityToken)'; \(source) })()"

        return WKUserScript(
          source: wrappedSource,
          injectionTime: injectionTime,
          forMainFrameOnly: mainFrameOnly,
          in: sandboxed ? .defaultClient : .page
        )
      }

      return nil
    }
  }()

  /// Scripts injected before all other scripts.
  private let baseScripts: [WKUserScript] = {
    [
      (WKUserScriptInjectionTime.atDocumentStart, mainFrameOnly: false, sandboxed: false),
      (WKUserScriptInjectionTime.atDocumentEnd, mainFrameOnly: false, sandboxed: false),
      (WKUserScriptInjectionTime.atDocumentStart, mainFrameOnly: false, sandboxed: true),
      (WKUserScriptInjectionTime.atDocumentEnd, mainFrameOnly: false, sandboxed: true),
    ].compactMap { (injectionTime, mainFrameOnly, sandboxed) in

      if let source = ScriptLoader.loadUserScript(named: "__firefox__") {
        return WKUserScript(
          source: source,
          injectionTime: injectionTime,
          forMainFrameOnly: mainFrameOnly,
          in: sandboxed ? .defaultClient : .page
        )
      }

      return nil
    }
  }()

  /// Whether or not a wallet is created and web3 provider scripts should be injected into the page
  // Fair Music Browser: 2.5.19. Kept for callers; no wallet provider script is ever injected.
  var isWalletCreated: Bool = false

  enum ScriptType: String, CaseIterable {
    case faviconFetcher
    case cookieBlocking
    case mediaBackgroundPlay
    case playlistMediaSource
    case playlist
    /// Fair Music Browser: not a script of its own. While it is on for a tab, `playlist` is
    /// injected with its ad removal off (`PlaylistScriptHandler.userScriptKeepingAds`).
    case playlistKeepsAds
    case nightMode
    case deAmp
    case requestBlocking
    case trackerProtectionStats
    case ethereumProvider
    case solanaProvider
    case cardanoProvider
    case searchResultAd
    case youtubeQuality
    case braveLeoAIChat
    case braveTranslate

    fileprivate var script: WKUserScript? {
      switch self {
      // Conditionally enabled scripts
      case .cookieBlocking:
        return Preferences.UserScript.cookieBlocking.value
          ? loadScript(named: "CookieControlScript") : nil
      case .mediaBackgroundPlay:
        return Preferences.UserScript.mediaBackgroundPlay.value
          ? loadScript(named: "MediaBackgroundingScript") : nil
      case .playlistMediaSource:
        return Preferences.UserScript.mediaSource.value
          ? loadScript(named: "PlaylistSwizzlerScript") : nil
      case .deAmp: return Preferences.UserScript.deAmp.value ? DeAmpScriptHandler.userScript : nil
      case .requestBlocking:
        return Preferences.UserScript.requestBlocking.value
          ? RequestBlockingContentScriptHandler.userScript : nil
      case .trackerProtectionStats:
        return Preferences.UserScript.trackingProtectionStats.value
          ? ContentBlockerHelper.userScript : nil
      // Fair Music Browser: 2.5.19. Wallet provider and Leo scripts are never built or injected.
      case .ethereumProvider, .solanaProvider, .cardanoProvider, .braveLeoAIChat:
        return nil
      case .searchResultAd: return BraveSearchResultAdScriptHandler.userScript

      // Always enabled scripts
      case .faviconFetcher: return FaviconScriptHandler.userScript
      case .nightMode: return DarkReaderScriptHandler.userScript
      case .playlist:
        return Preferences.UserScript.playlist.value ? PlaylistScriptHandler.userScript : nil
      case .playlistKeepsAds: return nil
      case .youtubeQuality:
        return Preferences.UserScript.youtubeQuality.value
          ? YoutubeQualityScriptHandler.userScript : nil
      case .braveTranslate:
        return Preferences.UserScript.translate.value && FeatureList.kBraveTranslateEnabled.enabled
          ? BraveTranslateScriptHandler.userScript : nil
      }
    }

    private func loadScript(named: String) -> WKUserScript? {
      guard var script = ScriptLoader.loadUserScript(named: named) else {
        return nil
      }

      script = ScriptLoader.secureScript(handlerNamesMap: [:], securityToken: "", script: script)
      return WKUserScript(
        source: script,
        injectionTime: .atDocumentStart,
        forMainFrameOnly: false,
        in: .page
      )
    }
  }

  public func loadScripts(
    into userContentController: WKUserContentController,
    scripts: Set<ScriptType>,
    tab: any TabState
  ) {
    if FeatureList.kUseProfileWebViewConfiguration.enabled
      || Preferences.UserScript.blockAllScripts.value
    {
      return
    }

    var scripts = scripts

    userContentController.do { scriptController in
      scriptController.removeAllUserScripts()
      tab.updateScripts()

      // Inject all base scripts
      self.baseScripts.forEach {
        scriptController.addUserScript($0)
      }

      // Inject specifically trackerProtectionStats BEFORE request blocking
      // this is because it needs to hook requests before requestBlocking
      if scripts.contains(.trackerProtectionStats),
        let script = self.dynamicScripts[.trackerProtectionStats]
      {
        scripts.remove(.trackerProtectionStats)
        scriptController.addUserScript(script)
      }

      // Inject specifically RequestBlocking BEFORE other scripts
      // this is because it needs to hook requests before RewardsReporting
      if scripts.contains(.requestBlocking), let script = self.dynamicScripts[.requestBlocking] {
        scripts.remove(.requestBlocking)
        scriptController.addUserScript(script)
      }

      // Inject all static scripts
      self.staticScripts.forEach {
        scriptController.addUserScript($0)
      }

      // Inject all scripts that are dynamic, but always enabled
      self.dynamicScripts.filter({ self.alwaysEnabledScripts.contains($0.key) }).forEach {
        if $0.key == .playlist, scripts.contains(.playlistKeepsAds),
          let script = PlaylistScriptHandler.userScriptKeepingAds
        {
          scriptController.addUserScript(script)
        } else {
          scriptController.addUserScript($0.value)
        }
      }

      // Inject all optional scripts
      self.dynamicScripts.filter({ scripts.contains($0.key) }).forEach {
        scriptController.addUserScript($0.value)
      }
    }
  }

  // TODO: Get rid of this OR refactor wallet and domain scripts
  func loadCustomScripts(
    into tab: some TabState,
    userScripts: Set<ScriptType>,
    customScripts: Set<UserScriptType>
  ) {
    if FeatureList.kUseProfileWebViewConfiguration.enabled
      || Preferences.UserScript.blockAllScripts.value
    {
      return
    }

    guard let userContentController = tab.configuration?.userContentController else {
      return
    }

    let logComponents = [
      userScripts.sorted(by: { $0.rawValue < $1.rawValue }).map { scriptType in
        " \(scriptType.rawValue)"
      }.joined(separator: "\n"),
      customScripts.sorted(by: { $0.order < $1.order }).map { scriptType in
        " #\(scriptType.order) \(scriptType.debugDescription)"
      }.joined(separator: "\n"),
    ]
    ContentBlockerManager.log.debug(
      "Loaded \(userScripts.count + customScripts.count) script(s): \n\(logComponents.joined(separator: "\n"))"
    )

    loadScripts(into: userContentController, scripts: userScripts, tab: tab)

    userContentController.do { scriptController in
      // Fair Music Browser: 2.5.19. No Brave Wallet provider (Ethereum, Solana, Cardano) is
      // ever injected into a page.

      // TODO: Refactor this and get rid of the `UserScriptType`
      // Inject Custom scripts
      for userScriptType in customScripts.sorted(by: { $0.order < $1.order }) {
        do {
          let script = try ScriptFactory.shared.makeScript(for: userScriptType)
          scriptController.addUserScript(script)
        } catch {
          assertionFailure(
            "Should never happen. The scripts are packed in the project and loading/modifying should always be possible."
          )
          Logger.module.error("\(error.localizedDescription)")
        }
      }
    }
  }
}
