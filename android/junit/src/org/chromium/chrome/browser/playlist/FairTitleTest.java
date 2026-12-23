/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

/** The title cases of the iPhone app's FairMusicLibraryTests and FairNowPlayingTests. */
@RunWith(JUnit4.class)
public class FairTitleTest {
    private static void assertSplit(String raw, String title, String artist) {
        FairTitle parts = FairTitle.split(raw);
        assertEquals(raw, title, parts.title);
        assertEquals(raw, artist, parts.artist);
    }

    @Test
    public void testTitleSplitsAtTheLastEnDash() {
        assertSplit("Clair de lune – Debussy", "Clair de lune", "Debussy");
        assertSplit("Suite – Prelude – Bach", "Suite – Prelude", "Bach");
    }

    @Test
    public void testVideoSiteTitlesPutTheArtistInTheNameLine() {
        assertSplit(
                "Rick Astley - Never Gonna Give You Up (Official Video) (4K Remaster)",
                "Never Gonna Give You Up",
                "Rick Astley");
        assertSplit("Carefree (Lyrics)", "Carefree", null);
        assertSplit("A - B - C", "A - B - C", null);
    }

    @Test
    public void testPublishedCreditPrecedesTitleHeuristics() {
        assertSplit(
                "First movement - Largo (Official Audio) – The Orchestra",
                "First movement - Largo",
                "The Orchestra");
        assertSplit(
                "A song (Lyric Video) - Artist | Producer", "A song", "Artist | Producer");
    }

    @Test
    public void testUploadClutterIsDroppedForDisplay() {
        assertSplit(
                "Paresh Pahuja _Dooron_Dooron #trending #viral #song – Rishu Music .",
                "Paresh Pahuja Dooron Dooron",
                "Rishu Music");
        assertSplit(
                "Kaafi Hai Na (Full Video) | Musafir Cafe | Singer – Label",
                "Kaafi Hai Na",
                "Label");
        assertEquals(
                "Dooron Dooron",
                FairTitle.split("Dooron Dooron ❤️ | Paresh Pahuja (Live)").title);
        assertEquals("'Butter'", FairTitle.split("'Butter' Official MV – Label").title);
        assertEquals(
                "Numb",
                FairTitle.split(
                                "Numb (Official Music Video) [4K UPGRADE] – Linkin Park – Linkin"
                                        + " Park")
                        .title);
        assertSplit(
                "Bob Marley & The Wailers - Three Little Birds (Official Music Video) –"
                        + " BobMarleyVEVO",
                "Three Little Birds",
                "Bob Marley & The Wailers");
        assertSplit(
                "Rammstein - Du Hast (Official 4K Video) – Rammstein Official",
                "Du Hast",
                "Rammstein");
        assertSplit(
                "Poets of the Fall - Carnival of Rust (Official Video w/ Lyrics) – Poets of the"
                        + " Fall (Official)",
                "Carnival of Rust",
                "Poets of the Fall");
        // Song names that look like notes stay, and so do music signs.
        assertEquals("Video", FairTitle.split("Video – India.Arie").title);
        assertEquals("Song #1", FairTitle.split("Song #1").title);
        assertEquals(
                "Dance (Live at The O2)",
                FairTitle.split("Dance (Live at The O2) – Rick Astley").title);
        assertEquals("Étude in C♯ ♪", FairTitle.split("Étude in C♯ ♪ 🎹").title);
    }

    @Test
    public void testTitleWithoutASplitHasNoName() {
        for (String raw :
                new String[] {"Gymnopédie No. 1", "Op. 28 - No. 4", "– Chopin", "Nocturne – ", ""}) {
            assertSplit(raw, raw.trim(), null);
        }
    }

    @Test
    public void testTheArtistBesideTheNameIsTheCredit() {
        FairTitle channel = FairTitle.of("Lovely Day", "BillWithersVEVO");
        assertEquals("Lovely Day", channel.title);
        assertEquals("Bill Withers", channel.artist);
        FairTitle small = FairTitle.of("Alphaville - Forever Young", "Alphaville (official)");
        assertEquals("Forever Young", small.title);
        assertEquals("Alphaville", small.artist);
        FairTitle dash = FairTitle.of("Queen – Bohemian Rhapsody", "Queen Official");
        assertEquals("Queen – Bohemian Rhapsody", dash.title);
        assertEquals("Queen", dash.artist);
        assertEquals("Adele", FairTitle.of("Adele - Hello", null).artist);
        assertEquals("Adele", FairTitle.of("Adele - Hello", " ").artist);
    }
}
