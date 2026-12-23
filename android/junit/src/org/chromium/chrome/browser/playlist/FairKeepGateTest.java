/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

import org.chromium.chrome.browser.playlist.FairKeepGate.Decision;
import org.chromium.chrome.browser.playlist.FairKeepGate.Song;

import java.util.Arrays;
import java.util.Collections;
import java.util.List;

/**
 * The iPhone app's PlaylistAutoAddGateTests. Its waiting and advertisement cases are the page
 * reporter's here (tests/fmb-preroll/fair_page_reporter.test.mjs): it counts the seconds of the
 * song itself, so nothing is held back for a deadline.
 */
@RunWith(JUnit4.class)
public class FairKeepGateTest {
    private static final String PAGE = "https://example.com/album";
    private static final String WATCH = "https://m.youtube.com/watch?v=dQw4w9WgXcQ";

    private static Song song(String page, String media, double seconds) {
        return new Song(page, media, seconds);
    }

    private static Decision heardFile(Song heard, Song... library) {
        return FairKeepGate.decide(heard, false, true, false, false, 10, Arrays.asList(library));
    }

    private static Decision heardStream(Song heard, Song... library) {
        return FairKeepGate.decide(heard, true, true, false, false, 10, Arrays.asList(library));
    }

    @Test
    public void testWatchIdentityIgnoresMixAndHostButNotVideo() {
        for (String host : new String[] {"www.youtube.com", "music.youtube.com", "youtube.com"}) {
            assertEquals(
                    WATCH,
                    FairKeepGate.songPage(
                            "https://" + host + "/watch?list=RDabc&v=dQw4w9WgXcQ&t=7#index"));
        }
        assertNotEquals(WATCH, FairKeepGate.songPage(WATCH + "x"));
        assertNotEquals(
                WATCH, FairKeepGate.songPage("https://notyoutube.com/watch?v=dQw4w9WgXcQ"));
        assertNotEquals(
                WATCH, FairKeepGate.songPage("https://m.youtube.com/results?v=dQw4w9WgXcQ"));
        assertEquals("https://a.example/ b", FairKeepGate.songPage("https://a.example/ b#c"));
    }

    @Test
    public void testTenHeardSecondsKeepASong() {
        Song heard = song(PAGE, "https://cdn.example/1.mp3", 200);
        List<Song> none = Collections.emptyList();
        assertEquals(
                Decision.IGNORE,
                FairKeepGate.decide(heard, false, true, false, false, 9.9, none));
        assertEquals(
                Decision.IGNORE,
                FairKeepGate.decide(heard, false, false, false, false, 60, none));
        assertEquals(
                Decision.KEEP, FairKeepGate.decide(heard, false, true, false, false, 10, none));
    }

    @Test
    public void testExistingMediaIsNotKeptTwice() {
        Song kept = song("https://example.com/other", "https://cdn.example/1.mp3", 200);
        assertEquals(
                Decision.ALREADY_KEPT,
                heardFile(song(PAGE, "https://cdn.example/1.mp3", 200), kept));
    }

    @Test
    public void testAnotherFileOnTheSamePageIsAnotherSong() {
        Song kept = song(PAGE, "https://cdn.example/1.mp3", 200);
        assertEquals(
                Decision.KEEP, heardFile(song(PAGE, "https://cdn.example/2.mp3", 200), kept));
        // A player that names its songs in the query.
        Song first = song(PAGE, "https://cdn.example/stream?id=1", 200);
        assertEquals(
                Decision.KEEP,
                heardFile(song(PAGE, "https://cdn.example/stream?id=2", 187), first));
    }

    @Test
    public void testASignedAddressIsTheSameSongAtTheNextVisit() {
        Song kept = song(PAGE + "#t=1", "https://cdn.example/1.mp3?token=old", 200);
        assertEquals(
                Decision.ALREADY_KEPT,
                heardFile(song(PAGE, "https://cdn.example/1.mp3?token=new", 201), kept));
        // Version 1.0 often saved no length.
        Song old = song(PAGE, "https://cdn.example/1.mp3?token=old", 0);
        assertEquals(
                Decision.ALREADY_KEPT,
                heardFile(song(PAGE, "https://cdn.example/1.mp3?token=new", 201), old));
    }

    @Test
    public void testAPageStandsForAStreamWithoutAnAddress() {
        Song kept = song(PAGE, "https://cdn.example/found.mp4", 200);
        assertEquals(Decision.ALREADY_KEPT, heardStream(song(PAGE, "", 200), kept));
        assertEquals(Decision.ALREADY_KEPT, heardStream(song(PAGE, "", 0), kept));
        assertEquals(Decision.KEEP, heardStream(song(PAGE + "/2", "", 200), kept));
        // The page went on to its next song.
        assertEquals(Decision.KEEP, heardStream(song(PAGE, "", 241), kept));
    }

    @Test
    public void testAWatchPageIsOneSongWhateverPlaysIt() {
        // Saved by 1.0 with the address the browser showed then.
        Song kept =
                song(
                        "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=RD1",
                        "https://r1.example/videoplayback?a=1",
                        212);
        assertEquals(Decision.ALREADY_KEPT, heardStream(song(WATCH, "", 212), kept));
        assertEquals(
                Decision.ALREADY_KEPT,
                heardFile(song(WATCH, "https://r2.example/videoplayback?a=2", 212), kept));
    }

    @Test
    public void testWhatCantBeCopiedSaysSo() {
        Song heard = song(PAGE, "https://cdn.example/1.mp3", 200);
        List<Song> none = Collections.emptyList();
        assertEquals(
                Decision.CANT_KEEP,
                FairKeepGate.decide(heard, false, true, true, false, 10, none));
        assertEquals(
                Decision.CANT_KEEP,
                FairKeepGate.decide(heard, false, true, false, true, 10, none));
        assertEquals(Decision.CANT_KEEP, heardFile(song(PAGE, "", 200)));
        assertEquals(Decision.CANT_KEEP, heardStream(song("http://example.com/", "", 200)));
    }

    @Test
    public void testAPageSavedAsASongBecomesTheFirstSongHeardThere() {
        String page = "https://label.example/track/one";
        Song saved = new Song("1", page, page, 0);
        Song heard = new Song(page, "https://cdn.example/1.mp3", 200);
        assertTrue(FairKeepGate.isSameSong(heard, false, saved));
        assertTrue(FairKeepGate.repairs(heard, false, saved));
        Song repaired = new Song("1", page, "https://cdn.example/1.mp3", 200);
        Song second = new Song(page, "https://cdn.example/2.mp3", 180);
        assertFalse(FairKeepGate.isSameSong(second, false, repaired));
        Song file = new Song("2", "https://x.example/a.mp3", "https://x.example/a.mp3", 100);
        assertFalse(FairKeepGate.repairs(file, false, file));
        assertTrue(FairKeepGate.isSameSong(file, false, file));
    }

    @Test
    public void testASongWithAnotherSongsNameIsCorrectedWhenHeardAgain() {
        Song kept = new Song("1", WATCH, "https://cdn.example/1.mp4", 249);
        Song heard = song(WATCH, "blob:https://m.youtube.com/1", 249.3);
        List<String> others = Arrays.asList("Yellow", "Love Me");
        assertTrue(FairKeepGate.isMisnamed(heard, "Runaway", kept, "Love Me", others));
        assertFalse(FairKeepGate.isMisnamed(heard, "Love Me", kept, "Love Me", others));
        assertFalse(FairKeepGate.isMisnamed(heard, "Runaway (Live)", kept, "Runaway", others));
        assertFalse(FairKeepGate.isMisnamed(heard, "", kept, "Love Me", others));
        // An advertisement that 1.0 kept in the song's place stays what it is.
        Song other = new Song("1", WATCH, "https://cdn.example/1.mp4", 20);
        assertFalse(FairKeepGate.isMisnamed(heard, "Runaway", other, "Love Me", others));
    }
}
