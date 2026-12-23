// Copyright 2026 The Music Browser Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

#ifndef BRAVE_COMPONENTS_PLAYLIST_CONTENT_BROWSER_FAIR_STREAM_SAVER_H_
#define BRAVE_COMPONENTS_PLAYLIST_CONTENT_BROWSER_FAIR_STREAM_SAVER_H_

#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "base/files/file_path.h"
#include "base/functional/callback.h"
#include "base/memory/scoped_refptr.h"
#include "base/memory/weak_ptr.h"
#include "brave/components/playlist/content/browser/fair_stream_list.h"
#include "url/gurl.h"

namespace base {
class SequencedTaskRunner;
}  // namespace base

namespace network {
class SharedURLLoaderFactory;
class SimpleURLLoader;
}  // namespace network

namespace playlist {

// Music Browser: makes the copy of one song that comes as a list of parts. All
// parts go into one file, and a list beside it says where each one is, so that
// the player knows the length and can go to any second, whatever the format.
class FairStreamSaver {
 public:
  // The names inside the song's folder. The app knows a finished copy by the
  // name of its list (FairSong.java).
  static constexpr base::FilePath::CharType kListFileName[] =
      FILE_PATH_LITERAL("song.m3u8");
  static constexpr char kPartsFileName[] = "song_parts";

  using ProgressCallback =
      base::RepeatingCallback<void(size_t saved_parts, size_t all_parts)>;
  // An empty path when it failed.
  using DoneCallback =
      base::OnceCallback<void(const base::FilePath& list_file, int64_t bytes)>;

  // `frame_url` is the document that played the song: its parts are asked for
  // as that document does.
  FairStreamSaver(scoped_refptr<network::SharedURLLoaderFactory> factory,
                  scoped_refptr<base::SequencedTaskRunner> file_task_runner,
                  const GURL& frame_url,
                  const base::FilePath& folder,
                  ProgressCallback on_progress,
                  DoneCallback on_done);
  FairStreamSaver(const FairStreamSaver&) = delete;
  FairStreamSaver& operator=(const FairStreamSaver&) = delete;
  // Stops it when it isn't done.
  ~FairStreamSaver();

  // `content` is what `list_url` answered.
  void Start(const std::string& content, const GURL& list_url);

 private:
  using BodyCallback = base::OnceCallback<void(std::optional<std::string>)>;

  void Fetch(const FairStreamList::Part& part, BodyCallback callback);
  void OnVariantFetched(const GURL& list_url, std::optional<std::string> body);
  void SaveParts(const std::string& content, const GURL& list_url);
  void OnFolderReady(bool is_ready);
  void FetchNextPart();
  void OnPartFetched(std::optional<std::string> body);
  void OnPartWritten(int64_t size, bool is_written);
  void OnListWritten(bool is_written);
  void Fail();

  scoped_refptr<network::SharedURLLoaderFactory> factory_;
  scoped_refptr<base::SequencedTaskRunner> file_task_runner_;
  const GURL frame_url_;
  const base::FilePath folder_;
  ProgressCallback on_progress_;
  DoneCallback on_done_;

  std::unique_ptr<network::SimpleURLLoader> loader_;
  FairStreamList list_;
  std::vector<int64_t> sizes_;

  base::WeakPtrFactory<FairStreamSaver> weak_factory_{this};
};

}  // namespace playlist

#endif  // BRAVE_COMPONENTS_PLAYLIST_CONTENT_BROWSER_FAIR_STREAM_SAVER_H_
