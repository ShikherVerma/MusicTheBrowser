/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

/**
 * Music Browser: when the one rating question may be asked: a kept song has ended, from the third
 * kept song on, nothing went wrong since the app started, and nothing is in the way. The iPhone
 * app's rule (FairReviewPrompt). Plain Java.
 */
public final class FairReviewGate {
    private static final int KEPT_SONGS = 3;

    private boolean mAsked;
    private boolean mHadProblem;

    /** {@code asked}: before, on this phone. */
    public FairReviewGate(boolean asked) {
        mAsked = asked;
    }

    /** A song couldn't be kept or played: no question until the app starts again. */
    public void hadProblem() {
        mHadProblem = true;
    }

    /** Returns true once at most. */
    public boolean asksAfterSong(int keptSongs, boolean isBusy) {
        if (mAsked || mHadProblem || isBusy || keptSongs < KEPT_SONGS) return false;
        mAsked = true;
        return true;
    }
}
