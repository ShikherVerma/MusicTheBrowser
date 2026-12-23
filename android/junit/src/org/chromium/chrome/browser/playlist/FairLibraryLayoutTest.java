/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

import org.chromium.chrome.browser.playlist.FairLibraryLayout.Mode;
import org.chromium.chrome.browser.playlist.FairLibraryLayout.Part;

import java.util.List;

@RunWith(JUnit4.class)
public class FairLibraryLayoutTest {
    @Test
    public void testNothingIsClaimedBeforeTheLibraryWasRead() {
        assertEquals(
                List.of(Part.HEADER), FairLibraryLayout.parts(Mode.LIBRARY, false, 0, 0, 0));
    }

    @Test
    public void testAnEmptyLibraryExplainsItself() {
        assertEquals(
                List.of(Part.HEADER, Part.EMPTY),
                FairLibraryLayout.parts(Mode.LIBRARY, true, 0, 0, 0));
    }

    @Test
    public void testPlaylistsStayReachableWithoutSongs() {
        assertEquals(
                List.of(Part.HEADER, Part.EMPTY, Part.PLAYLISTS_HEADING, Part.PLAYLISTS),
                FairLibraryLayout.parts(Mode.LIBRARY, true, 0, 0, 1));
    }

    @Test
    public void testMixesAndPlaylistsOnlyWhenThereAreSome() {
        assertEquals(
                List.of(Part.HEADER, Part.LATELY, Part.SONGS_HEADING, Part.SONGS),
                FairLibraryLayout.parts(Mode.LIBRARY, true, 1, 0, 0));
        assertEquals(
                List.of(
                        Part.HEADER,
                        Part.LATELY,
                        Part.MIXES,
                        Part.PLAYLISTS_HEADING,
                        Part.PLAYLISTS,
                        Part.SONGS_HEADING,
                        Part.SONGS),
                FairLibraryLayout.parts(Mode.LIBRARY, true, 10, 2, 3));
    }

    @Test
    public void testAListIsOnlyItsSongs() {
        assertEquals(
                List.of(Part.HEADER, Part.SONGS),
                FairLibraryLayout.parts(Mode.PLAYLIST, true, 3, 0, 3));
        assertEquals(List.of(Part.SONGS), FairLibraryLayout.parts(Mode.EDIT, true, 3, 2, 3));
        assertEquals(List.of(Part.SONGS), FairLibraryLayout.parts(Mode.SEARCH, true, 3, 2, 3));
        assertEquals(
                List.of(Part.NOTHING_FOUND), FairLibraryLayout.parts(Mode.SEARCH, true, 0, 2, 3));
    }
}
