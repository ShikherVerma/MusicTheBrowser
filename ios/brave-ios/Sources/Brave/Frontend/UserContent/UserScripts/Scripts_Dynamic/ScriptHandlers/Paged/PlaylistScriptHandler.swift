// Copyright 2020 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Data
import Foundation
import Web
import WebKit

/// Injects the legacy `PlaylistScript` and forwards detected media to the
/// tab's `PlaylistTabHelper`. All processing of the payload lives on the tab
/// helper so that it can be shared with `PlaylistJavaScriptFeature`; this
/// handler only parses the legacy `WKScriptMessage`.
class PlaylistScriptHandler: NSObject, TabContentScript {
  static let playlistLongPressed = "playlistLongPressed_\(uniqueID)"
  static let playlistProcessDocumentLoad = "playlistProcessDocumentLoad_\(uniqueID)"
  static let mediaCurrentTimeFromTag = "mediaCurrentTimeFromTag_\(uniqueID)"

  static let scriptName = "PlaylistScript"
  static let scriptId = UUID().uuidString
  static let messageHandlerName = "\(scriptName)_\(messageUUID)"
  static let scriptSandbox: WKContentWorld = .page
  static let userScript: WKUserScript? = makeUserScript(removesAds: true)
  /// Fair Music Browser: the same script with its ad removal off, for a page where ad blocking is
  /// off (Settings, "Block ads").
  static let userScriptKeepingAds: WKUserScript? = makeUserScript(removesAds: false)

  private static func makeUserScript(removesAds: Bool) -> WKUserScript? {
    guard var script = loadUserScript(named: scriptName) else {
      return nil
    }
    script = script.replacingOccurrences(of: "$<removesAds>", with: "\(removesAds)")

    return WKUserScript(
      source: secureScript(
        handlerNamesMap: [
          "$<message_handler>": messageHandlerName,
          "$<tagUUID>": "tagId_\(uniqueID)",
          "$<sendMessageTimeout>": "smt_\(uniqueID)",
          "$<playlistLongPressed>": playlistLongPressed,
          "$<playlistProcessDocumentLoad>": playlistProcessDocumentLoad,
          "$<mediaCurrentTimeFromTag>": mediaCurrentTimeFromTag,
        ],
        securityToken: scriptId,
        script: script
      ),
      injectionTime: .atDocumentStart,
      forMainFrameOnly: false,
      in: scriptSandbox
    )
  }

  func tab(
    _ tab: some TabState,
    receivedScriptMessage message: WKScriptMessage,
    replyHandler: @escaping (Any?, String?) -> Void
  ) {
    defer { replyHandler(nil, nil) }

    if !verifyMessage(message: message) {
      assertionFailure("Missing required security token.")
      return
    }

    // Fair Music Browser: the document of a subframe that sent the message (an embedded player).
    let frameURL = message.frameInfo.isMainFrame ? nil : message.frameInfo.request.url

    // Fair Music Browser v2: the page's own playback, not a detected item.
    if let body = message.body as? [String: Any],
      let event = PlaylistPageMediaEvent(scriptMessageBody: body)
    {
      if event.kind == .played, body["src"] != nil {
        tab.playlist?.confirmWatchPlayback(body, event: event, frameURL: frameURL)
      }
      tab.playlist?.processPageMediaEvent(event)
      return
    }

    // Ready state messages are informational only and require no processing.
    if ReadyState.from(message: message) != nil {
      return
    }

    let info = (message.body as? [String: Any]).flatMap(PlaylistInfo.from(dictionary:))
    tab.playlist?.processPlaylistInfo(item: info, frameURL: frameURL)
  }
}

extension PlaylistScriptHandler {
  struct ReadyState: Codable {
    let state: String

    static func from(message: WKScriptMessage) -> ReadyState? {
      if !JSONSerialization.isValidJSONObject(message.body) {
        return nil
      }

      guard
        let data = try? JSONSerialization.data(
          withJSONObject: message.body,
          options: [.fragmentsAllowed]
        )
      else {
        return nil
      }

      return try? JSONDecoder().decode(ReadyState.self, from: data)
    }
  }
}
