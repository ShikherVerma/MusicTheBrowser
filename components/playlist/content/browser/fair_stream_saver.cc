// Copyright 2026 The Music Browser Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

#include "brave/components/playlist/content/browser/fair_stream_saver.h"

#include <numeric>
#include <utility>

#include "base/files/file_util.h"
#include "base/functional/bind.h"
#include "base/strings/strcat.h"
#include "base/strings/string_number_conversions.h"
#include "base/task/sequenced_task_runner.h"
#include "net/http/http_request_headers.h"
#include "net/http/http_response_headers.h"
#include "net/traffic_annotation/network_traffic_annotation.h"
#include "net/url_request/referrer_policy.h"
#include "net/url_request/url_request_job.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/cpp/shared_url_loader_factory.h"
#include "services/network/public/cpp/simple_url_loader.h"
#include "services/network/public/mojom/fetch_api.mojom.h"
#include "services/network/public/mojom/url_response_head.mojom.h"
#include "url/origin.h"

namespace playlist {

namespace {

constexpr int kMaxTriesPerPart = 3;

constexpr net::NetworkTrafficAnnotationTag kTrafficAnnotation =
    net::DefineNetworkTrafficAnnotation("fair_stream_saver", R"(
      semantics {
        sender: "Music Browser library"
        description:
          "Fetches the parts of a song the user played on a web page, so that "
          "it plays again without a connection."
        trigger: "The user listened to a song on a web page."
        data: "None, other than the address of the page's site."
        destination: WEBSITE
      }
      policy {
        cookies_allowed: NO
        setting: "The song can be deleted in Music."
        policy_exception_justification: "Not implemented."
      })");

bool PrepareFolder(const base::FilePath& folder) {
  // What an earlier try left.
  base::DeleteFile(folder.AppendASCII(FairStreamSaver::kPartsFileName));
  return base::DirectoryExists(folder);
}

bool AppendPart(const base::FilePath& file, const std::string& part) {
  return base::PathExists(file) ? base::AppendToFile(file, part)
                                : base::WriteFile(file, part);
}

}  // namespace

FairStreamSaver::FairStreamSaver(
    scoped_refptr<network::SharedURLLoaderFactory> factory,
    scoped_refptr<base::SequencedTaskRunner> file_task_runner,
    const GURL& frame_url,
    const base::FilePath& folder,
    ProgressCallback on_progress,
    DoneCallback on_done)
    : factory_(std::move(factory)),
      file_task_runner_(std::move(file_task_runner)),
      frame_url_(frame_url),
      folder_(folder),
      on_progress_(std::move(on_progress)),
      on_done_(std::move(on_done)) {}

FairStreamSaver::~FairStreamSaver() = default;

void FairStreamSaver::Start(const std::string& content, const GURL& list_url) {
  const GURL variant = ChooseStreamVariant(content, list_url);
  if (!variant.is_valid()) {
    SaveParts(content, list_url);
    return;
  }
  FairStreamList::Part list;
  list.url = variant;
  Fetch(list, base::BindOnce(&FairStreamSaver::OnVariantFetched,
                             base::Unretained(this), variant));
}

void FairStreamSaver::OnVariantFetched(const GURL& list_url,
                                       std::optional<std::string> body) {
  if (!body) {
    Fail();
    return;
  }
  SaveParts(*body, list_url);
}

void FairStreamSaver::SaveParts(const std::string& content,
                                const GURL& list_url) {
  auto list = ParseStreamList(content, list_url);
  if (!list) {
    Fail();
    return;
  }
  list_ = *std::move(list);
  file_task_runner_->PostTaskAndReplyWithResult(
      FROM_HERE, base::BindOnce(&PrepareFolder, folder_),
      base::BindOnce(&FairStreamSaver::OnFolderReady,
                     weak_factory_.GetWeakPtr()));
}

void FairStreamSaver::OnFolderReady(bool is_ready) {
  if (!is_ready) {
    Fail();
    return;
  }
  FetchNextPart();
}

void FairStreamSaver::Fetch(const FairStreamList::Part& part,
                            BodyCallback callback) {
  auto request = std::make_unique<network::ResourceRequest>();
  request->url = part.url;
  request->credentials_mode = network::mojom::CredentialsMode::kOmit;
  if (frame_url_.SchemeIsHTTPOrHTTPS()) {
    request->referrer_policy =
        net::ReferrerPolicy::REDUCE_GRANULARITY_ON_TRANSITION_CROSS_ORIGIN;
    request->referrer = net::URLRequestJob::ComputeReferrerForPolicy(
        request->referrer_policy, frame_url_, part.url);
    const auto origin = url::Origin::Create(frame_url_);
    if (!origin.IsSameOriginWith(part.url)) {
      request->headers.SetHeader(net::HttpRequestHeaders::kOrigin,
                                 origin.Serialize());
    }
  }
  if (part.offset) {
    request->headers.SetHeader(
        net::HttpRequestHeaders::kRange,
        base::StrCat({"bytes=", base::NumberToString(*part.offset), "-",
                      base::NumberToString(*part.offset + part.length - 1)}));
  }
  loader_ =
      network::SimpleURLLoader::Create(std::move(request), kTrafficAnnotation);
  loader_->SetRetryOptions(
      kMaxTriesPerPart, network::SimpleURLLoader::RETRY_ON_5XX |
                            network::SimpleURLLoader::RETRY_ON_NETWORK_CHANGE);
  loader_->DownloadToString(
      factory_.get(), std::move(callback),
      network::SimpleURLLoader::kMaxBoundedStringDownloadSize);
}

void FairStreamSaver::FetchNextPart() {
  if (sizes_.size() == list_.parts.size()) {
    file_task_runner_->PostTaskAndReplyWithResult(
        FROM_HERE,
        base::BindOnce(
            [](const base::FilePath& file, const std::string& text) {
              return base::WriteFile(file, text);
            },
            folder_.Append(kListFileName),
            WriteLocalStreamList(list_, sizes_, kPartsFileName)),
        base::BindOnce(&FairStreamSaver::OnListWritten,
                       weak_factory_.GetWeakPtr()));
    return;
  }
  Fetch(list_.parts[sizes_.size()],
        base::BindOnce(&FairStreamSaver::OnPartFetched,
                       base::Unretained(this)));
}

void FairStreamSaver::OnPartFetched(std::optional<std::string> body) {
  const auto& part = list_.parts[sizes_.size()];
  // A server that ignores the range sends the whole file.
  if (body && part.offset && loader_->ResponseInfo() &&
      loader_->ResponseInfo()->headers &&
      loader_->ResponseInfo()->headers->response_code() == 200) {
    if (body->size() < static_cast<size_t>(*part.offset + part.length)) {
      body.reset();
    } else {
      body = body->substr(*part.offset, part.length);
    }
  }
  if (!body || body->empty()) {
    Fail();
    return;
  }
  const auto size = static_cast<int64_t>(body->size());
  file_task_runner_->PostTaskAndReplyWithResult(
      FROM_HERE,
      base::BindOnce(&AppendPart, folder_.AppendASCII(kPartsFileName),
                     *std::move(body)),
      base::BindOnce(&FairStreamSaver::OnPartWritten,
                     weak_factory_.GetWeakPtr(), size));
}

void FairStreamSaver::OnPartWritten(int64_t size, bool is_written) {
  if (!is_written) {
    Fail();
    return;
  }
  sizes_.push_back(size);
  on_progress_.Run(sizes_.size(), list_.parts.size());
  FetchNextPart();
}

void FairStreamSaver::OnListWritten(bool is_written) {
  if (!is_written) {
    Fail();
    return;
  }
  // May delete `this`.
  std::move(on_done_).Run(
      folder_.Append(kListFileName),
      std::accumulate(sizes_.begin(), sizes_.end(), int64_t{0}));
}

void FairStreamSaver::Fail() {
  loader_.reset();
  file_task_runner_->PostTask(
      FROM_HERE, base::BindOnce(base::IgnoreResult(&base::DeleteFile),
                                folder_.AppendASCII(kPartsFileName)));
  // May delete `this`.
  std::move(on_done_).Run(base::FilePath(), 0);
}

}  // namespace playlist
