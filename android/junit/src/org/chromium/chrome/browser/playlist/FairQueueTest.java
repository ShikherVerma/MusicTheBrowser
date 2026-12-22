/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Random;

/** The queue cases of the iPhone app's PlayerModelTests. */
@RunWith(JUnit4.class)
public class FairQueueTest {
    private static final List<String> SONGS = Arrays.asList("a", "b", "c", "d", "e");

    private static FairQueue queue(String start, boolean shuffled) {
        return FairQueue.of("Kept lately", SONGS, start, shuffled, new Random(7));
    }

    @Test
    public void testStandardQueueOrdering() {
        assertEquals(SONGS, queue(null, false).order());
        assertEquals("a", queue(null, false).current());
        FairQueue queue = queue("c", false);
        assertEquals(SONGS, queue.order());
        assertEquals(2, queue.index());
        assertEquals(Arrays.asList("d", "e"), queue.upNext());
    }

    @Test
    public void testShuffledQueueOrdering() {
        FairQueue queue = queue("c", true);
        assertEquals("c", queue.order().get(0));
        assertEquals(new HashSet<>(SONGS), new HashSet<>(queue.order()));
        assertEquals(5, queue.order().size());
        assertFalse(SONGS.equals(queue.order()));
        // Off again: the list's own order, at the same song.
        queue.setShuffled(false, new Random(7));
        assertEquals(SONGS, queue.order());
        assertEquals("c", queue.current());
    }

    @Test
    public void testShuffleAllStartsAnywhere() {
        HashSet<String> starts = new HashSet<>();
        for (int seed = 0; seed < 50; seed++) {
            starts.add(FairQueue.of("", SONGS, null, true, new Random(seed)).current());
        }
        assertEquals(new HashSet<>(SONGS), starts);
    }

    @Test
    public void testRelaunchBringsBackTheQueueTheSongPlayedFrom() {
        FairQueue queue = queue("b", true);
        queue.movedTo("d");
        FairQueue.Saved saved = FairQueue.restore(queue.save(41_500), SONGS);
        assertEquals(41_500, saved.positionMs);
        assertEquals("d", saved.queue.current());
        assertEquals("Kept lately", saved.queue.title());
        assertEquals(queue.order(), saved.queue.order());
        assertTrue(saved.queue.isShuffled());
        saved.queue.setShuffled(false, new Random());
        assertEquals(SONGS, saved.queue.order());
    }

    @Test
    public void testRelaunchLeavesOutDeletedSongs() {
        String saved = queue("b", false).save(1000);
        assertEquals(
                Arrays.asList("b", "e"),
                FairQueue.restore(saved, Arrays.asList("e", "b", "x")).queue.order());
        assertNull(FairQueue.restore(saved, Arrays.asList("a", "c")));
        assertNull(FairQueue.restore(saved, Collections.emptyList()));
    }

    @Test
    public void testDamagedStateBringsBackNothing() {
        assertNull(FairQueue.restore("", SONGS));
        assertNull(FairQueue.restore("2\n0\nfalse\na\nt\na\na", SONGS));
        assertNull(FairQueue.restore("1\nsoon\nfalse\na\nt\na\na", SONGS));
        String title = FairQueue.of("Two\nlines", SONGS, "a", false, new Random()).save(0);
        assertEquals("Two lines", FairQueue.restore(title, SONGS).queue.title());
    }

    @Test
    public void testADeletedSongGivesWayToTheNext() {
        FairQueue queue = queue("d", false);
        assertTrue(queue.remove("a"));
        assertEquals("d", queue.current());
        assertTrue(queue.remove("d"));
        assertEquals("e", queue.current());
        assertTrue(queue.remove("e"));
        assertEquals("c", queue.current());
        assertTrue(queue.remove("not in it"));
        assertTrue(queue.remove("b"));
        assertFalse(queue.remove("c"));
    }

    @Test
    public void testUnplayableSongsAreSkippedUntilAWholeQueueOfThem() {
        FairQueue queue = queue("a", false);
        for (int i = 0; i < 4; i++) assertTrue(queue.skipsUnplayable());
        assertFalse(queue.skipsUnplayable());
        assertTrue(queue.skipsUnplayable());
        queue.played();
        for (int i = 0; i < 4; i++) assertTrue(queue.skipsUnplayable());
        FairQueue alone = FairQueue.of("", Arrays.asList("a"), null, false, new Random());
        assertFalse(alone.skipsUnplayable());
    }
}
