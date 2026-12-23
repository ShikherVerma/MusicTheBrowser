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
        FairQueue restored = FairQueue.restore(queue.save(), SONGS);
        assertEquals("d", restored.current());
        assertEquals("Kept lately", restored.title());
        assertEquals(queue.order(), restored.order());
        assertTrue(restored.isShuffled());
        restored.setShuffled(false, new Random());
        assertEquals(SONGS, restored.order());
        assertEquals(SONGS, FairQueue.restore(queue("b", false).save(), SONGS).order());
    }

    @Test
    public void testOnlyTheSongThatWasOpenGoesOnWhereItWas() {
        FairQueue queue = queue("b", false);
        String position = queue.savePosition(41_500);
        assertEquals(41_500, queue.restorePosition(position));
        queue.movedTo("c");
        assertEquals(0, queue.restorePosition(position));
        assertEquals(0, queue.restorePosition(""));
        assertEquals(0, queue.restorePosition("c soon"));
        assertEquals(0, queue.restorePosition("c -5"));
    }

    @Test
    public void testRelaunchLeavesOutDeletedSongs() {
        String saved = queue("b", false).save();
        assertEquals(
                Arrays.asList("b", "e"),
                FairQueue.restore(saved, Arrays.asList("e", "b", "x")).order());
        assertNull(FairQueue.restore(saved, Arrays.asList("a", "c")));
        assertNull(FairQueue.restore(saved, Collections.emptyList()));
    }

    @Test
    public void testDamagedStateBringsBackNothing() {
        assertNull(FairQueue.restore("", SONGS));
        assertNull(FairQueue.restore("2\nfalse\na\nt\na\n", SONGS));
        assertNull(FairQueue.restore("1\ntrue\na\nt\na\n", SONGS));
        String title = FairQueue.of("Two\nlines", SONGS, "a", false, new Random()).save();
        assertEquals("Two lines", FairQueue.restore(title, SONGS).title());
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
