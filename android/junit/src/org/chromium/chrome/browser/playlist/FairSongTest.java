/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

@RunWith(JUnit4.class)
public class FairSongTest {
    private static FairSong.Builder song() {
        return new FairSong.Builder("1", "Carefree", "Kevin MacLeod")
                .heardOn("https://a.example/", "", "https://cdn.example/1.mp3", 205);
    }

    @Test
    public void testPlaysFromTheWebUntilItsCopyIsThere() {
        FairSong streamed = song().file(false, "https://cdn.example/1.mp3", "").build(null);
        assertFalse(streamed.hasCopy());
        assertEquals("https://cdn.example/1.mp3", streamed.source());
        assertEquals("https://a.example/", streamed.mediaPage);
        FairSong kept = song().file(true, "file:///p/1/media.mp3", "").build(streamed);
        assertTrue(kept.hasCopy());
        assertEquals("file:///p/1/media.mp3", kept.source());
        assertEquals("Carefree", kept.title);
        assertEquals("Kevin MacLeod", kept.artist);
    }

    @Test
    public void testAStreamListAloneIsNoCopy() {
        FairSong list = song().file(true, "file:///p/1/media.m3u8", "").build(null);
        assertFalse(list.hasCopy());
        assertTrue(list.hasOnlyList);
        FairSong joined =
                song().file(true, "file:///p/1/media.m3u8", "file:///p/1/all.mp4").build(null);
        assertEquals("file:///p/1/all.mp4", joined.source());
        assertFalse(joined.hasOnlyList);
        FairSong whole = song().file(true, "file:///p/1/song.m3u8", "").build(null);
        assertEquals("file:///p/1/song.m3u8", whole.source());
        assertFalse(whole.hasOnlyList);
    }

    @Test
    public void testAChangedNameIsReadAgain() {
        FairSong before = song().build(null);
        assertNull(new FairSong.Builder("1", "Untitled", null).build(before).artist);
    }

    @Test
    public void testLengths() {
        assertEquals(205.5, FairSong.secondsOf("205500000"), 0);
        assertEquals(0, FairSong.secondsOf(""), 0);
        assertEquals(0, FairSong.secondsOf(String.valueOf(Long.MAX_VALUE)), 0);
        assertEquals("3:25", song().build(null).length());
        assertEquals("", FairSong.length(0));
        assertEquals("0:00", FairSong.time(0));
        assertEquals("1:02:03", FairSong.time(3723));
    }

    @Test
    public void testSearchLooksInTitleAndArtist() {
        FairSong song = new FairSong.Builder("1", "Déjà Vu", "Beyoncé").build(null);
        assertTrue(song.matches(""));
        assertTrue(song.matches(" "));
        assertTrue(song.matches("deja"));
        assertTrue(song.matches("VU beyonce"));
        assertFalse(song.matches("deja carefree"));
        assertTrue(new FairSong.Builder("2", "Carefree", null).build(null).matches("free"));
    }
}
