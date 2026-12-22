/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.util.HashSet;
import java.util.Set;

/**
 * Music Browser: the free songs. Only songs whose copy is on the phone now count; a song on its way
 * holds its place. The iPhone app's rules (FairSaveBudget). Plain Java.
 */
public final class FairSaveBudget {
    private int mKeptCount;

    /** Saves that were asked for and haven't been answered. */
    private final Set<String> mPending = new HashSet<>();

    /** New songs whose copy is being made. */
    private final Set<String> mKeeping = new HashSet<>();

    public FairSaveBudget(int keptCount) {
        mKeptCount = Math.max(0, keptCount);
    }

    public int keptCount() {
        return mKeptCount;
    }

    public boolean reserve(String id, int limit, boolean unlocked) {
        if (mPending.contains(id)) return false;
        if (!unlocked && mKeptCount + mKeeping.size() + mPending.size() >= limit) return false;
        mPending.add(id);
        return true;
    }

    /** The save ended. {@code itemId} is the new song, which now holds the place; null for none. */
    public void finish(String id, String itemId) {
        if (mPending.remove(id) && itemId != null) mKeeping.add(itemId);
    }

    /** A song's copy ended. It counts at once, before the library is counted again. */
    public void copyEnded(String itemId, boolean kept) {
        if (mKeeping.remove(itemId) && kept) mKeptCount++;
    }

    /** The library was counted: a copy finished, or a song was deleted. */
    public void libraryCounted(int keptCount) {
        mKeptCount = Math.max(0, keptCount);
    }

    public boolean isPending(String id) {
        return mPending.contains(id);
    }
}
