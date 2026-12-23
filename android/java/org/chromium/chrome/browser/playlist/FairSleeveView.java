/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Outline;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.widget.ImageView;

/** Music Browser: a cover, always as large as it was made. */
@SuppressLint("AppCompatCustomView")
final class FairSleeveView extends ImageView {
    private static final int CORNER_DP = 3;

    private final int mSide;
    private final FairCovers mCovers;

    FairSleeveView(Context context, float sideDp) {
        this(context, sideDp, CORNER_DP);
    }

    FairSleeveView(Context context, float sideDp, float cornerDp) {
        super(context);
        mSide = FairStyle.dp(context, sideDp);
        mCovers = new FairCovers(context, mSide, this::setImageDrawable);
        setScaleType(ScaleType.CENTER_CROP);
        setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        int corner = FairStyle.dp(context, cornerDp);
        setOutlineProvider(
                new ViewOutlineProvider() {
                    @Override
                    public void getOutline(View view, Outline outline) {
                        outline.setRoundRect(0, 0, view.getWidth(), view.getHeight(), corner);
                    }
                });
        setClipToOutline(true);
    }

    void show(FairSong song) {
        mCovers.show(song);
    }

    void show(String title, String artist, String cover) {
        mCovers.show(title, artist, cover);
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        setMeasuredDimension(mSide, mSide);
    }
}
