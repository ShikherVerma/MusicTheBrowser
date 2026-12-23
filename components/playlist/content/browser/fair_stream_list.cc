// Copyright 2026 The Music Browser Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

#include "brave/components/playlist/content/browser/fair_stream_list.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <utility>

#include "base/check_op.h"
#include "base/strings/strcat.h"
#include "base/strings/string_number_conversions.h"
#include "base/strings/string_split.h"
#include "base/strings/string_util.h"

namespace playlist {

namespace {

// A picture we don't show shouldn't take the phone's space.
constexpr int64_t kMostBitsPerSecond = 1'500'000;

std::vector<std::string_view> LinesOf(std::string_view content) {
  return base::SplitStringPiece(content, "\n", base::TRIM_WHITESPACE,
                                base::SPLIT_WANT_NONEMPTY);
}

// NAME=value,NAME="value, with a comma"
std::map<std::string, std::string, std::less<>> AttributesOf(
    std::string_view line) {
  std::map<std::string, std::string, std::less<>> attributes;
  size_t at = line.find(':');
  if (at == std::string_view::npos) {
    return attributes;
  }
  ++at;
  while (at < line.size()) {
    const size_t equals = line.find('=', at);
    if (equals == std::string_view::npos) {
      break;
    }
    const auto name = base::TrimWhitespaceASCII(line.substr(at, equals - at),
                                                base::TRIM_ALL);
    size_t start = equals + 1;
    size_t end;
    if (start < line.size() && line[start] == '"') {
      ++start;
      end = std::min(line.find('"', start), line.size());
      at = std::min(line.find(',', end), line.size());
    } else {
      end = std::min(line.find(',', start), line.size());
      at = end;
    }
    attributes[std::string(name)] = std::string(line.substr(start, end - start));
    ++at;
  }
  return attributes;
}

std::string_view Find(
    const std::map<std::string, std::string, std::less<>>& attributes,
    std::string_view name) {
  const auto it = attributes.find(name);
  return it == attributes.end() ? std::string_view() : it->second;
}

// "length[@offset]"; without an offset it goes on after the piece before.
bool ReadByteRange(std::string_view value,
                   int64_t next_offset,
                   FairStreamList::Part& part) {
  const auto pieces = base::SplitStringPiece(value, "@", base::TRIM_WHITESPACE,
                                             base::SPLIT_WANT_ALL);
  int64_t offset = next_offset;
  if (pieces.empty() || !base::StringToInt64(pieces[0], &part.length) ||
      part.length <= 0) {
    return false;
  }
  if (pieces.size() > 1 && !base::StringToInt64(pieces[1], &offset)) {
    return false;
  }
  if (offset < 0) {
    return false;
  }
  part.offset = offset;
  return true;
}

}  // namespace

FairStreamList::FairStreamList() = default;
FairStreamList::FairStreamList(FairStreamList&&) = default;
FairStreamList& FairStreamList::operator=(FairStreamList&&) = default;
FairStreamList::~FairStreamList() = default;

bool IsStreamList(std::string_view content) {
  constexpr std::string_view kByteOrderMark = "\xEF\xBB\xBF";
  if (content.starts_with(kByteOrderMark)) {
    content.remove_prefix(kByteOrderMark.size());
  }
  return base::TrimWhitespaceASCII(content, base::TRIM_LEADING)
      .starts_with("#EXTM3U");
}

GURL ChooseStreamVariant(std::string_view content, const GURL& list_url) {
  struct Variant {
    GURL url;
    int64_t bits_per_second = 0;
    bool is_sound_only = false;
    std::string sound_group;
  };
  std::vector<Variant> variants;
  // The sound of each group that has a list of its own.
  std::map<std::string, GURL, std::less<>> sounds;
  std::optional<Variant> next;
  for (const auto line : LinesOf(content)) {
    if (line.starts_with("#EXT-X-MEDIA:")) {
      const auto attributes = AttributesOf(line);
      if (Find(attributes, "TYPE") == "AUDIO" &&
          !Find(attributes, "URI").empty()) {
        auto& sound = sounds[std::string(Find(attributes, "GROUP-ID"))];
        if (!sound.is_valid() || Find(attributes, "DEFAULT") == "YES") {
          sound = list_url.Resolve(Find(attributes, "URI"));
        }
      }
    } else if (line.starts_with("#EXT-X-STREAM-INF:")) {
      const auto attributes = AttributesOf(line);
      next.emplace();
      base::StringToInt64(Find(attributes, "BANDWIDTH"),
                          &next->bits_per_second);
      next->sound_group = Find(attributes, "AUDIO");
      const auto codecs = Find(attributes, "CODECS");
      next->is_sound_only =
          Find(attributes, "RESOLUTION").empty() && !codecs.empty() &&
          std::ranges::all_of(
              base::SplitStringPiece(codecs, ",", base::TRIM_WHITESPACE,
                                     base::SPLIT_WANT_NONEMPTY),
              [](std::string_view codec) {
                return codec.starts_with("mp4a") || codec.starts_with("opus") ||
                       codec.starts_with("Opus") || codec.starts_with("fLaC") ||
                       codec.starts_with("flac") || codec.starts_with("ac-3") ||
                       codec.starts_with("ec-3") || codec.starts_with("mp3");
              });
    } else if (!line.starts_with("#") && next) {
      next->url = list_url.Resolve(line);
      if (next->url.is_valid()) {
        variants.push_back(*std::move(next));
      }
      next.reset();
    }
  }
  if (variants.empty()) {
    return GURL();
  }

  const auto best = std::ranges::max_element(
      variants, [](const Variant& a, const Variant& b) {
        const auto rank = [](const Variant& v) {
          const bool is_small = v.bits_per_second <= kMostBitsPerSecond;
          // Of those that are too large the smallest is the best.
          return std::pair(v.is_sound_only ? 2 : is_small ? 1 : 0,
                           v.is_sound_only || is_small ? v.bits_per_second
                                                       : -v.bits_per_second);
        };
        return rank(a) < rank(b);
      });
  const auto sound = sounds.find(best->sound_group);
  return sound != sounds.end() && sound->second.is_valid() ? sound->second
                                                           : best->url;
}

std::optional<FairStreamList> ParseStreamList(std::string_view content,
                                              const GURL& list_url) {
  if (!IsStreamList(content)) {
    return std::nullopt;
  }

  FairStreamList list;
  FairStreamList::Part next;
  GURL last_url;
  int64_t last_end = 0;
  std::string_view next_range;
  bool has_end = false;
  bool has_sound = false;
  for (const auto line : LinesOf(content)) {
    if (line.starts_with("#EXTINF:")) {
      const auto value = line.substr(8);
      base::StringToDouble(value.substr(0, value.find(',')), &next.seconds);
    } else if (line.starts_with("#EXT-X-BYTERANGE:")) {
      next_range = line.substr(17);
    } else if (line == "#EXT-X-DISCONTINUITY") {
      next.is_discontinuity = true;
    } else if (line.starts_with("#EXT-X-KEY:") ||
               line.starts_with("#EXT-X-SESSION-KEY:")) {
      if (Find(AttributesOf(line), "METHOD") != "NONE") {
        return std::nullopt;
      }
    } else if (line.starts_with("#EXT-X-MAP:")) {
      const auto attributes = AttributesOf(line);
      FairStreamList::Part header;
      header.is_header = true;
      header.url = list_url.Resolve(Find(attributes, "URI"));
      const auto range = Find(attributes, "BYTERANGE");
      if (!header.url.SchemeIsHTTPOrHTTPS() ||
          (!range.empty() && !ReadByteRange(range, 0, header))) {
        return std::nullopt;
      }
      list.parts.push_back(std::move(header));
    } else if (line == "#EXT-X-ENDLIST") {
      has_end = true;
    } else if (!line.starts_with("#")) {
      next.url = list_url.Resolve(line);
      if (!next.url.SchemeIsHTTPOrHTTPS()) {
        return std::nullopt;
      }
      if (!next_range.empty()) {
        if (!ReadByteRange(next_range, next.url == last_url ? last_end : 0,
                           next)) {
          return std::nullopt;
        }
        last_end = *next.offset + next.length;
      }
      last_url = next.url;
      list.parts.push_back(std::move(next));
      next = FairStreamList::Part();
      next_range = {};
      has_sound = true;
    }
  }
  if (!has_end || !has_sound) {
    return std::nullopt;
  }
  return list;
}

std::string WriteLocalStreamList(const FairStreamList& list,
                                 const std::vector<int64_t>& sizes,
                                 std::string_view file_name) {
  CHECK_EQ(list.parts.size(), sizes.size());
  double longest = 1;
  for (const auto& part : list.parts) {
    longest = std::max(longest, part.seconds);
  }
  std::string text = base::StrCat(
      {"#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:",
       base::NumberToString(static_cast<int64_t>(std::ceil(longest))),
       "\n#EXT-X-PLAYLIST-TYPE:VOD\n"});
  int64_t offset = 0;
  for (size_t i = 0; i < list.parts.size(); ++i) {
    const auto& part = list.parts[i];
    const auto range = base::StrCat(
        {base::NumberToString(sizes[i]), "@", base::NumberToString(offset)});
    offset += sizes[i];
    if (part.is_header) {
      base::StrAppend(&text, {"#EXT-X-MAP:URI=\"", file_name,
                              "\",BYTERANGE=\"", range, "\"\n"});
      continue;
    }
    if (part.is_discontinuity) {
      text += "#EXT-X-DISCONTINUITY\n";
    }
    base::StrAppend(&text,
                    {"#EXTINF:", base::NumberToString(part.seconds),
                     ",\n#EXT-X-BYTERANGE:", range, "\n", file_name, "\n"});
  }
  text += "#EXT-X-ENDLIST\n";
  return text;
}

}  // namespace playlist
