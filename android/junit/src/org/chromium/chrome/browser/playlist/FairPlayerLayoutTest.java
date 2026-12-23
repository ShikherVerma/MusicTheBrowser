/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

/** The iPhone app's FairNowPlayingLayoutTests, on Android's screens. */
@RunWith(JUnit4.class)
public class FairPlayerLayoutTest {
    private static void assertFits(FairPlayerLayout layout, float width, float height) {
        assertTrue(
                FairPlayerLayout.TOP_BAR
                                + FairPlayerLayout.COVER_TOP
                                + layout.cover
                                + layout.heightWithoutRows()
                                + layout.rows * layout.row
                        <= height + 1);
        float record =
                (width - layout.cover) / 2
                        + layout.recordShift
                        + layout.cover * FairPlayerLayout.RECORD;
        assertTrue("on the screen", record <= width - 7);
        assertTrue("peeks out", record > (width + layout.cover) / 2);
    }

    @Test
    public void testThePictureOfTheDesign() {
        // 412 x 915, less a status bar of 44 and a gesture bar of 24.
        FairPlayerLayout layout = new FairPlayerLayout(412, 847, 1);
        assertEquals(312, layout.cover);
        assertEquals(2, layout.rows);
        assertFits(layout, 412, 847);
    }

    @Test
    public void testASmallPhoneKeepsOneSongOfUpNext() {
        FairPlayerLayout layout = new FairPlayerLayout(320, 592, 1);
        assertEquals(1, layout.rows);
        assertTrue(layout.cover >= 160);
        assertFalse(layout.isWide);
    }

    @Test
    public void testLargeTextTakesFromTheCoverNotFromTheTitle() {
        FairPlayerLayout normal = new FairPlayerLayout(412, 847, 1);
        FairPlayerLayout large = new FairPlayerLayout(412, 847, 2);
        assertTrue(large.titleBlock > normal.titleBlock);
        assertTrue(large.cover < normal.cover);
        assertTrue(large.cover >= 160);
    }

    @Test
    public void testLandscapePutsTheCoverBesideTheControls() {
        FairPlayerLayout layout = new FairPlayerLayout(867, 360, 1);
        assertTrue(layout.isWide);
        assertTrue(layout.cover <= 360 - FairPlayerLayout.TOP_BAR);
        assertTrue(layout.cover + layout.recordShift < 867 / 2);
    }
}
