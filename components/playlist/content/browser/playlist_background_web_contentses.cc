/* Copyright (c) 2024 The Brave Authors. All rights reserved.
 * This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at https://mozilla.org/MPL/2.0/. */

#include "brave/components/playlist/content/browser/playlist_background_web_contentses.h"

#include <utility>
#include <vector>

#include "base/check.h"
#include "base/containers/flat_set.h"
#include "base/feature_list.h"
#include "base/functional/bind.h"
#include "base/json/values_util.h"
#include "base/no_destructor.h"
#include "base/values.h"
#include "brave/components/playlist/content/browser/playlist_background_web_contents_helper.h"
#include "brave/components/playlist/core/common/features.h"
#include "content/public/browser/navigation_controller.h"
#include "content/public/browser/web_contents.h"
#include "net/base/schemeful_site.h"
#include "third_party/blink/public/common/user_agent/user_agent_metadata.h"

namespace {
const char* GetUserAgentOverride(const GURL& url) {
  // iPhone iOS 13.2.3 - Safari 13.0.3
  static constexpr char kUserAgentOverride[] =
      "Mozilla/5.0 (iPhone; CPU iPhone OS 13_2_3 like Mac OS X) "
      "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/13.0.3 "
      "Mobile/15E148 "
      "Safari/604.1";

  if (base::FeatureList::IsEnabled(playlist::features::kPlaylistFakeUA)) {
    return kUserAgentOverride;
  }

  static const base::NoDestructor<base::flat_set<net::SchemefulSite>> kSites{
      {net::SchemefulSite(GURL("https://ted.com"))}};

  return kSites->contains(net::SchemefulSite(url)) ? kUserAgentOverride
                                                   : nullptr;
}
}  // namespace

namespace playlist {

PlaylistBackgroundWebContentses::PlaylistBackgroundWebContentses(
    content::BrowserContext* context,
    PlaylistService* service)
    : context_(context), service_(service) {}

PlaylistBackgroundWebContentses::~PlaylistBackgroundWebContentses() = default;

PlaylistBackgroundWebContentses::Request::Request() = default;
PlaylistBackgroundWebContentses::Request::~Request() = default;

// static
bool PlaylistBackgroundWebContentses::IsWantedMedia(
    const mojom::PlaylistItem& item,
    base::TimeDelta wanted_duration) {
  if (item.is_blob_from_media_source) {
    return false;
  }

  // The same song can differ by a moment between the page's stream and its file.
  constexpr auto kTolerance = base::Seconds(3);
  const auto duration =
      base::ValueToTimeDelta(base::Value(item.duration))
      .value_or(base::TimeDelta());
  if (!wanted_duration.is_positive() || !duration.is_positive() ||
      duration.is_max()) {
    return true;  // Not known: nothing speaks against it.
  }
  return (duration - wanted_duration).magnitude() <= kTolerance;
}

void PlaylistBackgroundWebContentses::Add(
    const GURL& url,
    PlaylistMediaHandler::OnceCallback on_media_detected_callback,
    base::TimeDelta timeout,
    base::TimeDelta wanted_duration) {
  auto web_contents = content::WebContents::Create(
      content::WebContents::CreateParams(context_));
  web_contents->SetAudioMuted(true);

  auto* const contents = web_contents.get();
  PlaylistBackgroundWebContentsHelper::CreateForWebContents(
      contents, service_.get(),
      base::BindRepeating(&PlaylistBackgroundWebContentses::OnMediaDetected,
                          weak_factory_.GetWeakPtr(), contents,
                          wanted_duration));

  auto load_url_params = content::NavigationController::LoadURLParams(url);
  if (auto* ua_override = GetUserAgentOverride(url)) {
    web_contents->SetUserAgentOverride(
        blink::UserAgentOverride::UserAgentOnly(ua_override),
        /* override_in_new_tabs = */ true);
    load_url_params.override_user_agent =
        content::NavigationController::UA_OVERRIDE_TRUE;
  }
  web_contents->GetController().LoadURLWithParams(load_url_params);

  auto& request = background_web_contentses_[std::move(web_contents)];
  request.callback = std::move(on_media_detected_callback);
  request.timer.Start(FROM_HERE, timeout,
                      base::BindOnce(&PlaylistBackgroundWebContentses::Remove,
                                     weak_factory_.GetWeakPtr(), contents,
                                     GURL(),
                                     std::vector<mojom::PlaylistItemPtr>()));
}

void PlaylistBackgroundWebContentses::OnMediaDetected(
    content::WebContents* web_contents,
    base::TimeDelta wanted_duration,
    GURL url,
    std::vector<mojom::PlaylistItemPtr> items) {
  std::erase_if(items, [&](const auto& item) {
    return !IsWantedMedia(*item, wanted_duration);
  });
  // An ad, or a player that hasn't got its song yet: wait for the next media.
  if (!items.empty()) {
    Remove(web_contents, std::move(url), std::move(items));
  }
}

void PlaylistBackgroundWebContentses::Reset() {
  background_web_contentses_.clear();
}

void PlaylistBackgroundWebContentses::Remove(
    content::WebContents* web_contents,
    GURL url,
    std::vector<mojom::PlaylistItemPtr> items) {
  const auto it = background_web_contentses_.find(web_contents);
  CHECK(it != background_web_contentses_.cend());
  it->second.timer.Stop();  // no-op if called by the timer
  auto on_media_detected_callback = std::move(it->second.callback);
  background_web_contentses_.erase(it);

  std::move(on_media_detected_callback).Run(std::move(url), std::move(items));
}

}  // namespace playlist
