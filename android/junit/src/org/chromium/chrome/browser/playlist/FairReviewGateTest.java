/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

@RunWith(JUnit4.class)
public class FairReviewGateTest {
    @Test
    public void testAsksOnceFromTheThirdKeptSongOn() {
        FairReviewGate gate = new FairReviewGate(false);
        assertFalse(gate.asksAfterSong(0, false));
        assertFalse(gate.asksAfterSong(2, false));
        assertTrue(gate.asksAfterSong(3, false));
        assertFalse(gate.asksAfterSong(4, false));
        assertFalse(new FairReviewGate(true).asksAfterSong(50, false));
    }

    @Test
    public void testWaitsWhileSomethingIsInTheWay() {
        FairReviewGate gate = new FairReviewGate(false);
        assertFalse(gate.asksAfterSong(5, true));
        assertTrue(gate.asksAfterSong(6, false));
    }

    @Test
    public void testNeverAfterAProblem() {
        FairReviewGate gate = new FairReviewGate(false);
        gate.hadProblem();
        assertFalse(gate.asksAfterSong(5, false));
    }
}
