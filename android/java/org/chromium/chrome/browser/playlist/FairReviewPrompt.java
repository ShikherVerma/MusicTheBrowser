/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;

import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;

import org.chromium.chrome.browser.preferences.ChromeSharedPreferences;

/** Music Browser: Google's rating sheet, once, when {@link FairReviewGate} allows it. */
final class FairReviewPrompt {
    private static final String ASKED_KEY = "fair.asked_for_review";

    private static FairReviewGate sGate;

    private static FairReviewGate gate() {
        if (sGate == null) {
            sGate =
                    new FairReviewGate(
                            ChromeSharedPreferences.getInstance().readBoolean(ASKED_KEY, false));
        }
        return sGate;
    }

    static void hadProblem() {
        gate().hadProblem();
    }

    /** A kept song ended and nothing plays any more. */
    static void afterSong(Activity activity, boolean isBusy) {
        if (activity.isFinishing() || activity.isDestroyed()) return;
        if (!gate().asksAfterSong(FairSaveCount.get(activity).count(), isBusy)) return;
        ChromeSharedPreferences.getInstance().writeBoolean(ASKED_KEY, true);
        ReviewManager manager = ReviewManagerFactory.create(activity);
        manager.requestReviewFlow()
                .addOnSuccessListener(
                        review -> {
                            if (activity.isFinishing() || activity.isDestroyed()) return;
                            manager.launchReviewFlow(activity, review);
                        });
    }

    private FairReviewPrompt() {}
}
