// Copyright 2026 The Music Browser Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

#include "brave/components/playlist/content/browser/fair_stream_list.h"

#include "testing/gtest/include/gtest/gtest.h"
#include "url/gurl.h"

namespace playlist {

namespace {
const GURL& ListURL() {
  static const GURL url("https://cdn.example/a/list.m3u8?sig=1");
  return url;
}
}  // namespace

TEST(FairStreamListTest, KnowsAListByItsFirstLine) {
  EXPECT_TRUE(IsStreamList("\xEF\xBB\xBF#EXTM3U\n"));
  EXPECT_FALSE(IsStreamList("<html>#EXTM3U"));
  EXPECT_FALSE(IsStreamList(""));
}

TEST(FairStreamListTest, ChoosesTheSoundAlone) {
  EXPECT_EQ(GURL("https://cdn.example/a/sound.m3u8"),
            ChooseStreamVariant(
                "#EXTM3U\n"
                "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"a\",NAME=\"x, "
                "y\",URI=\"sound.m3u8\"\n"
                "#EXT-X-STREAM-INF:BANDWIDTH=900000,AUDIO=\"a\"\n"
                "picture.m3u8\n",
                ListURL()));
  EXPECT_EQ(GURL("https://cdn.example/b.m3u8"),
            ChooseStreamVariant(
                "#EXTM3U\n"
                "#EXT-X-STREAM-INF:BANDWIDTH=900000,CODECS=\"avc1.4d,mp4a.40.2"
                "\",RESOLUTION=640x360\nc.m3u8\n"
                "#EXT-X-STREAM-INF:BANDWIDTH=64000,CODECS=\"mp4a.40.5\"\n"
                "a.m3u8\n"
                "#EXT-X-STREAM-INF:BANDWIDTH=128000,CODECS=\"mp4a.40.2\"\n"
                "/b.m3u8\n",
                ListURL()));
}

TEST(FairStreamListTest, ChoosesTheBestSmallPicture) {
  EXPECT_EQ(GURL("https://cdn.example/a/middle.m3u8"),
            ChooseStreamVariant("#EXTM3U\n"
                                "#EXT-X-STREAM-INF:BANDWIDTH=5000000\n"
                                "large.m3u8\n"
                                "#EXT-X-STREAM-INF:BANDWIDTH=1200000\n"
                                "middle.m3u8\n"
                                "#EXT-X-STREAM-INF:BANDWIDTH=300000\n"
                                "small.m3u8\n",
                                ListURL()));
  EXPECT_FALSE(
      ChooseStreamVariant("#EXTM3U\n#EXTINF:2,\n1.ts\n#EXT-X-ENDLIST\n",
                          ListURL())
          .is_valid());
}

TEST(FairStreamListTest, WritesWhereEachPartIs) {
  const auto list = ParseStreamList(
      "#EXTM3U\r\n#EXT-X-TARGETDURATION:10\r\n"
      "#EXT-X-MAP:URI=\"init.mp4?t=1\"\r\n"
      "#EXTINF:9.9,\r\n1.m4s\r\n"
      "#EXTINF:3.25,Title\r\nhttps://other.example/2.m4s\r\n"
      "#EXT-X-ENDLIST\r\n",
      ListURL());
  ASSERT_TRUE(list);
  ASSERT_EQ(3u, list->parts.size());
  EXPECT_EQ(GURL("https://cdn.example/a/init.mp4?t=1"), list->parts[0].url);
  EXPECT_EQ(GURL("https://cdn.example/a/1.m4s"), list->parts[1].url);
  EXPECT_EQ(
      "#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:10\n"
      "#EXT-X-PLAYLIST-TYPE:VOD\n"
      "#EXT-X-MAP:URI=\"song_parts\",BYTERANGE=\"5@0\"\n"
      "#EXTINF:9.9,\n#EXT-X-BYTERANGE:100@5\nsong_parts\n"
      "#EXTINF:3.25,\n#EXT-X-BYTERANGE:40@105\nsong_parts\n"
      "#EXT-X-ENDLIST\n",
      WriteLocalStreamList(*list, {5, 100, 40}, "song_parts"));
}

TEST(FairStreamListTest, FollowsThePiecesOfOneFile) {
  const auto list = ParseStreamList(
      "#EXTM3U\n#EXTINF:2,\n#EXT-X-BYTERANGE:100@20\nall.ts\n"
      "#EXTINF:2,\n#EXT-X-BYTERANGE:50\nall.ts\n#EXT-X-ENDLIST\n",
      ListURL());
  ASSERT_TRUE(list);
  EXPECT_EQ(20, list->parts[0].offset);
  EXPECT_EQ(120, list->parts[1].offset);
  EXPECT_EQ(50, list->parts[1].length);
}

TEST(FairStreamListTest, LeavesProtectedAndLiveStreamsAlone) {
  EXPECT_FALSE(ParseStreamList("#EXTM3U\n#EXTINF:2,\n1.ts\n", ListURL()));
  EXPECT_FALSE(ParseStreamList(
      "#EXTM3U\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"skd://k\"\n"
      "#EXTINF:2,\n1.ts\n#EXT-X-ENDLIST\n",
      ListURL()));
  EXPECT_FALSE(ParseStreamList("#EXTM3U\n#EXTINF:2,\nfile:///etc/hosts\n"
                               "#EXT-X-ENDLIST\n",
                               ListURL()));
  EXPECT_TRUE(ParseStreamList("#EXTM3U\n#EXT-X-KEY:METHOD=NONE\n#EXTINF:2,\n"
                              "1.ts\n#EXT-X-ENDLIST\n",
                              ListURL()));
}

}  // namespace playlist
