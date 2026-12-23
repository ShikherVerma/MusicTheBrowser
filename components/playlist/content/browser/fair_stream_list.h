// Copyright 2026 The Music Browser Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

#ifndef BRAVE_COMPONENTS_PLAYLIST_CONTENT_BROWSER_FAIR_STREAM_LIST_H_
#define BRAVE_COMPONENTS_PLAYLIST_CONTENT_BROWSER_FAIR_STREAM_LIST_H_

#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "url/gurl.h"

namespace playlist {

// Music Browser: a song that comes as a list of parts (HLS, RFC 8216).
struct FairStreamList {
  struct Part {
    GURL url;
    // Set when the part is a piece of a larger file.
    std::optional<int64_t> offset;
    int64_t length = 0;
    double seconds = 0;
    // What a player must read before the parts that follow; not sound itself.
    bool is_header = false;
    bool is_discontinuity = false;
  };

  FairStreamList();
  FairStreamList(FairStreamList&&);
  FairStreamList& operator=(FairStreamList&&);
  ~FairStreamList();

  std::vector<Part> parts;
};

bool IsStreamList(std::string_view content);

// The list to follow when `content` only names other lists: the sound alone
// where there is one, else the best of the small pictures. Invalid when
// `content` is itself a list of parts.
GURL ChooseStreamVariant(std::string_view content, const GURL& list_url);

// Null for a list that never leads to a whole song we may keep: a live or a
// protected one.
std::optional<FairStreamList> ParseStreamList(std::string_view content,
                                              const GURL& list_url);

// The list of the saved copy: every part is a piece of the file `file_name`
// beside it. `sizes` has the bytes of each part.
std::string WriteLocalStreamList(const FairStreamList& list,
                                 const std::vector<int64_t>& sizes,
                                 std::string_view file_name);

}  // namespace playlist

#endif  // BRAVE_COMPONENTS_PLAYLIST_CONTENT_BROWSER_FAIR_STREAM_LIST_H_
