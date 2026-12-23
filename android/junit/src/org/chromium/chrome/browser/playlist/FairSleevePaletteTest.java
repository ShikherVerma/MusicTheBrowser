/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

@RunWith(JUnit4.class)
public class FairSleevePaletteTest {
    @Test
    public void testTheEmptyLibrarysSleeveIsStraw() {
        // As in the design and on the iPhone: "Music" is printed on straw.
        assertEquals(0xffefe1b8, FairSleevePalette.paper("Music"));
        assertEquals(0xff6b5a2a, FairSleevePalette.band("Music"));
    }

    @Test
    public void testMarkIsTheFirstLetterOrDigit() {
        assertEquals("P", FairSleevePalette.mark("“pehli Baarish”"));
        assertEquals("9", FairSleevePalette.mark("(99 Luftballons)"));
        assertEquals("प", FairSleevePalette.mark("पहली"));
        assertEquals("", FairSleevePalette.mark("…"));
    }
}
