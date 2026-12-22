/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

import org.chromium.chrome.browser.playlist.FairMixes.Kind;
import org.chromium.chrome.browser.playlist.FairMixes.Mix;
import org.chromium.chrome.browser.playlist.FairMixes.Song;

import java.time.Instant;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/** The mix cases of the iPhone app's FairMusicShelfTests. */
@RunWith(JUnit4.class)
public class FairMixesTest {
    private static final Instant NOW = Instant.parse("2026-12-21T12:00:00Z");

    private static Song song(int id, String title, int daysAgo, int hour) {
        return new Song(
                String.valueOf(id),
                FairTitle.split(title).artist,
                NOW.truncatedTo(ChronoUnit.DAYS)
                        .minus(daysAgo, ChronoUnit.DAYS)
                        .plus(hour, ChronoUnit.HOURS));
    }

    /** "Prateek Kuhad: 1 3 5", "THIS_WEEK: 1 2 3". */
    private static List<String> mixes(Song... songs) {
        List<String> shown = new ArrayList<>();
        for (Mix mix : FairMixes.from(Arrays.asList(songs), NOW, ZoneOffset.UTC)) {
            String name = mix.kind == Kind.ARTIST ? mix.artist : mix.kind.name();
            shown.add(name + ": " + String.join(" ", mix.songIds));
        }
        return shown;
    }

    @Test
    public void testArtistMixesNeedThreeSongsAndTheBiggestComeFirst() {
        assertEquals(
                Arrays.asList("Prateek Kuhad: 1 3 5 8", "Gorillaz: 2 4 6"),
                mixes(
                        song(1, "cold/mess – Prateek Kuhad", 10, 12),
                        song(2, "Gorillaz - Feel Good Inc. (Official Video)", 10, 12),
                        song(3, "Kasoor – Prateek Kuhad", 11, 12),
                        song(4, "Gorillaz - On Melancholy Hill", 11, 12),
                        song(5, "Tum Jab Paas – Prateek Kuhad", 12, 12),
                        song(6, "Gorillaz - Clint Eastwood", 12, 12),
                        song(7, "Sonne – Rammstein", 13, 12),
                        song(8, "Prateek Kuhad - Raat Raazi", 13, 12)));
    }

    @Test
    public void testTimeMixesUseTheDateAddedAndSkipTheWholeLibrary() {
        Song[] songs = {
            song(1, "A", 1, 23), song(2, "B", 2, 2), song(3, "C", 3, 22), song(4, "D", 4, 12),
            song(5, "E", 30, 12),
        };
        assertEquals(Arrays.asList("AFTER_DARK: 1 2 3", "THIS_WEEK: 1 2 3 4"), mixes(songs));
        // Everything kept this week is the library itself, not a mix.
        assertEquals(Arrays.asList("AFTER_DARK: 1 2 3"), mixes(Arrays.copyOf(songs, 4)));
    }

    @Test
    public void testLabelChannelsMakeNoArtistMix() {
        assertEquals(
                Arrays.asList("Rammstein: 7 8 9"),
                mixes(
                        song(1, "Kesariya | Brahmastra | Arijit Singh – T-Series", 10, 12),
                        song(2, "Kaise Hua | Kabir Singh | Vishal Mishra – T-Series", 10, 12),
                        song(3, "Tum Se Hi | Jab We Met | Mohit Chauhan – T-Series", 11, 12),
                        song(4, "Chan Chan – World Circuit Records", 11, 12),
                        song(5, "Amor Verdadero – World Circuit Records", 12, 12),
                        song(6, "El Cuarto de Tula – World Circuit Records", 12, 12),
                        song(7, "Sonne – Rammstein", 13, 12),
                        song(8, "Du Hast – Rammstein", 13, 12),
                        song(9, "Engel – Rammstein", 13, 12)));
    }

    @Test
    public void testTooFewSongsMakeNoMixes() {
        assertTrue(mixes(song(1, "A – X", 0, 23), song(2, "B – X", 0, 23)).isEmpty());
    }

    @Test
    public void testSongsKeptByTheFirstVersionHaveNoDateAndAreInNoTimeMix() {
        Song[] songs = new Song[4];
        for (int i = 0; i < 4; i++) songs[i] = new Song(String.valueOf(i), null, null);
        assertTrue(mixes(songs).isEmpty());
    }
}
