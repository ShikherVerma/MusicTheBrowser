/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.annotation.SuppressLint;
import android.content.Context;
import android.view.View;
import android.widget.ImageView;

/** Music Browser: a record of a fixed size with a song's cover as its label. */
@SuppressLint("AppCompatCustomView")
final class FairRecordView extends ImageView {
    private final int mSide;
    private final FairRecordDrawable mRecord;
    private final FairCovers mCovers;

    FairRecordView(Context context, float sideDp, float labelScale) {
        super(context);
        mSide = FairStyle.dp(context, sideDp);
        mRecord = new FairRecordDrawable(context, labelScale);
        mCovers = new FairCovers(context, Math.round(mSide * labelScale), mRecord::setLabel);
        setImageDrawable(mRecord);
        setScaleType(ScaleType.FIT_XY);
        setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
    }

    void show(String title, String artist, String cover) {
        mCovers.show(title, artist, cover);
    }

    void setSpinning(boolean spinning) {
        mRecord.setSpinning(spinning);
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        setMeasuredDimension(mSide, mSide);
    }
}
