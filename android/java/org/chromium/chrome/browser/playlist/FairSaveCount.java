/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.pm.ApplicationInfo;

import androidx.lifecycle.LiveData;
import androidx.lifecycle.MutableLiveData;

import org.chromium.base.CommandLine;

/**
 * Music Browser: the songs kept now, which is what the free songs count. {@link FairLibrary} counts
 * them; {@link FairSaveBudget} has the rules. The first version counted every song ever saved, in
 * "fair.saved_song_count" and in Block Store: those are left as they were and no longer read, so
 * everyone has as much room as before, or more.
 */
public final class FairSaveCount {
    private static final int FREE_SONGS = 1000;
    private static final String LIMIT_SWITCH = "fair-free-song-limit";

    private static FairSaveCount sInstance;

    private final FairSaveBudget mBudget = new FairSaveBudget(0);
    private final MutableLiveData<Integer> mCount = new MutableLiveData<>(0);
    private final int mLimit;

    public static FairSaveCount get(Context context) {
        if (sInstance == null) sInstance = new FairSaveCount(context);
        return sInstance;
    }

    private FairSaveCount(Context context) {
        mLimit = readLimit(context);
    }

    private static int readLimit(Context context) {
        boolean isDebuggable =
                (context.getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
        if (isDebuggable && CommandLine.getInstance().hasSwitch(LIMIT_SWITCH)) {
            try {
                int limit =
                        Integer.parseInt(CommandLine.getInstance().getSwitchValue(LIMIT_SWITCH));
                if (limit > 0) return limit;
            } catch (NumberFormatException notANumber) {
                // The real limit.
            }
        }
        return FREE_SONGS;
    }

    public int count() {
        return mBudget.keptCount();
    }

    /** The count, whenever it changes. */
    public LiveData<Integer> changes() {
        return mCount;
    }

    public int limit() {
        return mLimit;
    }

    /** Whether the free songs are nearly used up, so the screens say how many are left. */
    public boolean isNearLimit() {
        return count() >= mLimit * 9 / 10;
    }

    boolean reserve(String id, boolean unlocked) {
        return mBudget.reserve(id, mLimit, unlocked);
    }

    /** The save asked for as {@code id} ended; {@code songId} is the new song, null for none. */
    void finish(String id, String songId) {
        mBudget.finish(id, songId);
    }

    void copyEnded(String songId, boolean kept) {
        mBudget.copyEnded(songId, kept);
        publish();
    }

    void libraryCounted(int kept) {
        mBudget.libraryCounted(kept);
        publish();
    }

    private void publish() {
        if (mCount.getValue() != count()) mCount.setValue(count());
    }
}
