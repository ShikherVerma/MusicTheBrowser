/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

/** The iPhone app's FairSaveBudgetTests. */
@RunWith(JUnit4.class)
public class FairSaveBudgetTest {
    @Test
    public void testOnlyKeptSongsCount() {
        FairSaveBudget budget = new FairSaveBudget(0);
        assertTrue(budget.reserve("duplicate", 3, false));
        budget.finish("duplicate", null);
        assertEquals(0, budget.keptCount());
        for (String id : new String[] {"one", "two", "three"}) {
            assertTrue(budget.reserve(id, 3, false));
            budget.finish(id, id);
        }
        // A failed copy doesn't count and frees its place.
        budget.copyEnded("three", false);
        budget.copyEnded("one", true);
        budget.copyEnded("two", true);
        assertEquals(2, budget.keptCount());
        assertTrue(budget.reserve("four", 3, false));
    }

    @Test
    public void testSongsBeingKeptHoldTheirSlot() {
        FairSaveBudget budget = new FairSaveBudget(2);
        assertTrue(budget.reserve("third", 3, false));
        budget.finish("third", "third");
        assertFalse(budget.reserve("fourth", 3, false));
        budget.copyEnded("third", true);
        assertEquals(3, budget.keptCount());
        assertFalse(budget.reserve("fourth", 3, false));
    }

    @Test
    public void testInFlightSavesReserveTheLastSlot() {
        FairSaveBudget budget = new FairSaveBudget(2);
        assertTrue(budget.reserve("third", 3, false));
        assertTrue(budget.isPending("third"));
        assertFalse(budget.reserve("fourth", 3, false));
        budget.finish("third", null);
        assertTrue(budget.reserve("fourth", 3, false));
    }

    @Test
    public void testRepeatedCallbacksNeverCountTwice() {
        FairSaveBudget budget = new FairSaveBudget(0);
        assertTrue(budget.reserve("same", 3, false));
        assertFalse(budget.reserve("same", 3, false));
        budget.finish("same", "song");
        budget.finish("same", "song");
        budget.copyEnded("song", true);
        budget.copyEnded("song", true);
        assertEquals(1, budget.keptCount());
    }

    @Test
    public void testUnlockLiftsTheCountLimitNotDeduplication() {
        FairSaveBudget budget = new FairSaveBudget(1000);
        assertFalse(budget.reserve("new", 1000, false));
        assertTrue(budget.reserve("new", 1000, true));
        assertFalse(budget.reserve("new", 1000, true));
        budget.finish("new", "new");
        budget.copyEnded("new", true);
        assertEquals(1001, budget.keptCount());
    }

    @Test
    public void testOverTheLimitOnlyNewSavesAreRefused() {
        FairSaveBudget budget = new FairSaveBudget(1200);
        assertFalse(budget.reserve("new", 1000, false));
        budget.libraryCounted(1001);
        assertFalse(budget.reserve("new", 1000, false));
        assertEquals(1001, budget.keptCount());
    }

    @Test
    public void testDeletingASongGivesItsSlotBack() {
        FairSaveBudget budget = new FairSaveBudget(3);
        assertFalse(budget.reserve("four", 3, false));
        budget.libraryCounted(2);
        assertTrue(budget.reserve("four", 3, false));
    }

    @Test
    public void testReinstallStartsFromTheLibrary() {
        FairSaveBudget budget = new FairSaveBudget(0);
        assertTrue(budget.reserve("first", 1000, false));
    }
}
