/* Copyright (c) 2022 The Brave Authors. All rights reserved.
 * This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at https://mozilla.org/MPL/2.0/. */

package org.chromium.chrome.browser.omnibox;

import android.content.Context;
import android.content.res.ColorStateList;
import android.util.AttributeSet;
import android.view.View;
import android.widget.ImageButton;

import androidx.constraintlayout.widget.ConstraintLayout;
import androidx.core.widget.ImageViewCompat;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.omnibox.status.StatusView;
import org.chromium.chrome.browser.playlist.FairPageStatus.Sign;

public class BraveLocationBarLayout extends LocationBarLayout {
    // Music Browser: Brave's QR button has become the sign that the page's song is kept.
    private final ImageButton mQRButton;
    private Sign mFairSign = Sign.NONE;
    private boolean mCanShowFairSign;

    public BraveLocationBarLayout(Context context, AttributeSet attrs) {
        super(context, attrs);
        mQRButton = findViewById(R.id.qr_button);
    }

    public BraveLocationBarLayout(Context context, AttributeSet attrs, int layoutId) {
        super(context, attrs, layoutId);
        mQRButton = findViewById(R.id.qr_button);
    }

    @Override
    protected void onFinishInflate() {
        super.onFinishInflate();

        StatusView statusView = findViewById(R.id.location_bar_status);
        statusView.setBackgroundDrawable(null);

        // Ensure these location bar buttons are aligned to parent by top/bottom. Otherwise they
        // look as misaligned.
        tieTopAndBottomToParent(R.id.location_bar_status);
        tieTopAndBottomToParent(R.id.bookmark_button);
        tieTopAndBottomToParent(R.id.mic_button);
        tieTopAndBottomToParent(R.id.delete_button);
        tieTopAndBottomToParent(R.id.install_button);
    }

    void tieTopAndBottomToParent(int id) {
        View view = findViewById(id);
        ConstraintLayout.LayoutParams params =
                (ConstraintLayout.LayoutParams) view.getLayoutParams();
        params.bottomToBottom = ConstraintLayout.LayoutParams.PARENT_ID;
        params.topToTop = ConstraintLayout.LayoutParams.PARENT_ID;
        view.setLayoutParams(params);
    }

    public void setFairSignListener(OnClickListener listener) {
        mQRButton.setOnClickListener(listener);
    }

    public void setFairSign(Sign sign) {
        if (mFairSign == sign) return;
        mFairSign = sign;
        updateFairSign();
    }

    /** Not while the address is being typed. */
    void setCanShowFairSign(boolean canShow) {
        mCanShowFairSign = canShow;
        updateFairSign();
    }

    /** While a song is being kept, the ring around the record says so. */
    private void updateFairSign() {
        boolean isKept = mFairSign == Sign.KEPT;
        boolean shows = mCanShowFairSign && (isKept || mFairSign == Sign.NOT_KEPT);
        mQRButton.setVisibility(shows ? VISIBLE : GONE);
        if (!shows) return;
        mQRButton.setImageResource(isKept ? R.drawable.fair_ic_check : R.drawable.fair_ic_not_kept);
        ImageViewCompat.setImageTintList(
                mQRButton,
                ColorStateList.valueOf(
                        getContext()
                                .getColor(
                                        isKept
                                                ? R.color.fair_accent
                                                : R.color.fair_ink_secondary)));
        mQRButton.setContentDescription(
                getContext()
                        .getString(
                                isKept
                                        ? R.string.fair_address_kept
                                        : R.string.fair_address_not_kept));
    }
}
