// Copyright (c) 2025 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import Foundation

/// Fair Music Browser: a policy decider can cancel a navigation and load another address instead
/// (an http address upgraded to https). Chromium discards the tab's pending navigation when it
/// gets the cancel, so a load started before that loses its history entry: the page loads, but the
/// tab keeps that first address for every later address the page moves to on its own. The load
/// waits here until the decision has been handed over.
final class PolicyDecision: @unchecked Sendable {
  /// The decision that the current task is making.
  @TaskLocal private static var current: PolicyDecision?

  private let tabID: UUID
  /// False once the web view has the decision; a later load goes straight to it.
  private var isPending = true
  /// The load that a policy decider asked for.
  private var nextRequest: URLRequest?

  private init(tabID: UUID) {
    self.tabID = tabID
  }

  /// Keeps `request` until the decision is handed over, if the current task is deciding a
  /// navigation of the tab. Returns whether it was kept.
  static func hold(_ request: URLRequest, for tabID: UUID) -> Bool {
    guard let current, current.isPending, current.tabID == tabID else { return false }
    current.nextRequest = request
    return true
  }

  /// Runs `decide`, hands its result over with `answer`, then loads what was asked for meanwhile.
  @MainActor static func make(
    for tabID: UUID,
    decide: @MainActor () async -> WebPolicyDecision,
    answer: @MainActor (WebPolicyDecision) -> Void,
    load: @MainActor (URLRequest) -> Void
  ) async {
    let decision = PolicyDecision(tabID: tabID)
    let policy = await $current.withValue(decision) { await decide() }
    decision.isPending = false
    answer(policy)
    if let request = decision.nextRequest {
      load(request)
    }
  }
}

class TabCWVNavigationHandler: NSObject, BraveWebViewNavigationDelegate {
  private weak var tab: ChromiumTabState?

  init(tab: ChromiumTabState) {
    self.tab = tab
  }

  public func webView(
    _ webView: CWVWebView,
    shouldBlockJavaScriptFor request: URLRequest
  ) -> Bool {
    guard let tab, let delegate = tab.delegate else { return false }
    return delegate.tab(tab, shouldBlockJavaScriptForRequest: request)
  }

  public func webView(
    _ webView: CWVWebView,
    shouldBlockUniversalLinksFor request: URLRequest
  ) -> Bool {
    guard let tab, let delegate = tab.delegate else { return false }
    return delegate.tab(tab, shouldBlockUniversalLinksForRequest: request)
  }

  public func webView(
    _ webView: CWVWebView,
    alternateRequestFor request: URLRequest
  ) -> URLRequest? {
    guard let tab, let delegate = tab.delegate else { return nil }
    return delegate.tab(tab, alternateRequestFor: request)
  }

  func webView(
    _ webView: CWVWebView,
    userAgentForUserAgentType userAgentType: CWVUserAgentType,
    request: URLRequest
  ) -> String? {
    guard let tab, let delegate = tab.delegate else { return nil }
    return delegate.tab(tab, userAgentForType: .init(userAgentType), request: request)
  }

  public func webView(
    _ webView: CWVWebView,
    didRequestHTTPAuthFor protectionSpace: URLProtectionSpace,
    proposedCredential: URLCredential,
    completionHandler handler: @escaping (String?, String?) -> Void
  ) {
    Task { @MainActor in
      guard let tab, let delegate = tab.delegate else {
        handler(nil, nil)
        return
      }
      let resolvedCredential = await delegate.tab(
        tab,
        didRequestHTTPAuthFor: protectionSpace,
        proposedCredential: proposedCredential
      )
      handler(resolvedCredential?.user, resolvedCredential?.password)
    }
  }

  public func webViewDidStartNavigation(_ webView: CWVWebView) {
    guard let tab else { return }
    tab.didStartNavigation()
  }

  public func webView(
    _ webView: CWVWebView,
    decidePolicyFor navigationAction: BraveNavigationAction,
    decisionHandler: @escaping (CWVNavigationActionPolicy) -> Void
  ) {
    guard let tab else { return }
    let navigationType: WebNavigationType = {
      if navigationAction.navigationType.contains(.forwardBack) {
        return .backForward
      }
      switch navigationAction.navigationType.coreType {
      case .link:
        return .linkActivated
      case .reload:
        return .reload
      case .formSubmit:
        return .formSubmitted
      default:
        return .other
      }
    }()

    Task { @MainActor in
      await PolicyDecision.make(for: tab.id) {
        await tab.shouldAllowRequest(
          navigationAction.request,
          requestInfo: .init(
            navigationType: navigationType,
            isMainFrame: navigationAction.isTargetFrameMain,
            isNewWindow: navigationAction.navigationType == .newWindow,
            isUserInitiated: navigationAction.isUserInitiated,
            isCrossOriginFrame: navigationAction.isTargetFrameCrossOrigin,
            isCrossOriginWindow: navigationAction.isTargetWindowCrossOrigin,
            hasUserTappedRecently: navigationAction.hasTappedRecently
          )
        )
      } answer: { policy in
        decisionHandler(policy == .allow ? .allow : .cancel)
      } load: { request in
        tab.loadRequest(request)
      }
    }
  }

  public func webViewDidCommitNavigation(_ webView: CWVWebView) {
    guard let tab else { return }

    if let wkWebView = webView.internalWebView {
      let isBlank = webView.lastCommittedURL?.scheme == "about"
      wkWebView.isOpaque = !isBlank
      wkWebView.backgroundColor = isBlank ? UIColor.systemBackground : nil
    }

    tab.isRestoring = false
    tab.didCommitNavigation()
  }

  func webViewDidCommitSameDocumentNavigation(_ webView: CWVWebView) {
    tab?.didCommitSameDocumentNavigation()
  }

  public func webViewDidRedirectNavigation(_ webView: CWVWebView) {
    guard let tab else { return }
    tab.didRedirectNavigation()
  }

  public func webView(
    _ webView: CWVWebView,
    decidePolicyFor navigationResponse: CWVNavigationResponse,
    decisionHandler: @escaping (CWVNavigationResponsePolicy) -> Void
  ) {
    guard let tab else { return }
    Task { @MainActor in
      await PolicyDecision.make(for: tab.id) {
        await tab.shouldAllowResponse(
          navigationResponse.response,
          responseInfo: .init(isForMainFrame: navigationResponse.isForMainFrame)
        )
      } answer: { policy in
        decisionHandler(policy == .allow ? .allow : .cancel)
      } load: { request in
        tab.loadRequest(request)
      }
    }
  }

  public func webViewDidFinishNavigation(_ webView: CWVWebView) {
    guard let tab else { return }
    tab.didFinishNavigation()
  }

  public func webView(_ webView: CWVWebView, didFailNavigationWithError error: any Error) {
    guard let tab else { return }
    tab.didFailNavigation(with: error)
  }

  func webViewWebContentProcessDidTerminate(_ webView: CWVWebView) {
    tab?.renderProcessTerminated()
  }

  public func webView(_ webView: CWVWebView, didRequestDownloadWith task: CWVDownloadTask) {
    guard let tab else { return }
    let pendingDownload = ChromiumDownload(
      downloadTask: task,
      didFinish: { [weak tab] download, error in
        guard let tab else { return }
        tab.downloadDelegate?.tab(tab, didFinishDownload: download, error: error)
      }
    )
    tab.downloadDelegate?.tab(tab, didCreateDownload: pendingDownload)
  }

  func webView(_ webView: CWVWebView, frameDidBecomeAvailable frame: BraveWebFrame) {
    tab?.frameDidBecomeAvailable(
      frame: .init(
        frameID: frame.frameID,
        isMainFrame: frame.isMainFrame,
        originURL: frame.securityOrigin.url,
        url: frame.url
      )
    )
  }
}
