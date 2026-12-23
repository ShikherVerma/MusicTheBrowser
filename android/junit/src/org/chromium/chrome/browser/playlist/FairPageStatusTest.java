/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;
import org.junit.runner.RunWith;
import org.junit.runners.JUnit4;

import org.chromium.chrome.browser.playlist.FairPageStatus.Reason;
import org.chromium.chrome.browser.playlist.FairPageStatus.Sign;

@RunWith(JUnit4.class)
public class FairPageStatusTest {
    private final FairPageStatus mStatus = new FairPageStatus();

    @Test
    public void testASongGoesFromKeepingToKept() {
        mStatus.showsPage("https://a.example/song");
        assertEquals(Sign.NONE, mStatus.sign());
        mStatus.keeping("one");
        assertEquals(Sign.KEEPING, mStatus.sign());
        mStatus.copyEnded("another", false);
        assertEquals(Sign.KEEPING, mStatus.sign());
        mStatus.copyEnded("one", true);
        assertEquals(Sign.KEPT, mStatus.sign());
        assertEquals("one", mStatus.songId());
    }

    @Test
    public void testTheSignLeavesWithItsPage() {
        mStatus.showsPage("https://a.example/song");
        mStatus.kept("one");
        mStatus.showsPage("https://a.example/song#comments");
        assertEquals(Sign.KEPT, mStatus.sign());
        mStatus.showsPage("https://a.example/next");
        assertEquals(Sign.NONE, mStatus.sign());
        // The copy goes on; the new page has nothing to say about it.
        mStatus.copyEnded("one", true);
        assertEquals(Sign.NONE, mStatus.sign());
    }

    @Test
    public void testAFailedCopySaysSoEachTimeAndCanBeTriedAgain() {
        mStatus.showsPage("https://a.example/song");
        mStatus.keeping("one");
        assertTrue(mStatus.notKept(Reason.FAILED, "one"));
        assertEquals(Reason.FAILED, mStatus.reason());
        mStatus.keeping("one");
        assertNull(mStatus.reason());
        assertTrue(mStatus.notKept(Reason.FAILED, "one"));
    }

    @Test
    public void testAProtectedSiteIsToldOnce() {
        mStatus.showsPage("https://a.example/1");
        assertTrue(mStatus.notKept(Reason.PROTECTED, null));
        assertFalse(mStatus.notKept(Reason.PROTECTED, null));
        mStatus.showsPage("https://a.example/2");
        assertFalse(mStatus.notKept(Reason.PROTECTED, null));
        assertEquals(Sign.NOT_KEPT, mStatus.sign());
        mStatus.showsPage("https://b.example/1");
        assertTrue(mStatus.notKept(Reason.PROTECTED, null));
    }

    @Test
    public void testAnUnknownReasonIsToldOncePerPageAndTheLimitOnce() {
        mStatus.showsPage("https://a.example/1");
        assertTrue(mStatus.notKept(Reason.UNKNOWN, null));
        assertFalse(mStatus.notKept(Reason.UNKNOWN, null));
        assertTrue(mStatus.notKept(Reason.LIMIT, null));
        mStatus.showsPage("https://a.example/2");
        assertTrue(mStatus.notKept(Reason.UNKNOWN, null));
        assertFalse(mStatus.notKept(Reason.LIMIT, null));
        assertEquals(Reason.LIMIT, mStatus.reason());
    }

    @Test
    public void testADeletedSongLeavesNoSign() {
        mStatus.showsPage("https://a.example/1");
        mStatus.kept("one");
        mStatus.deleted("two");
        assertEquals(Sign.KEPT, mStatus.sign());
        mStatus.deleted("one");
        assertEquals(Sign.NONE, mStatus.sign());
    }
}
