/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;

import com.bumptech.glide.Glide;
import com.bumptech.glide.request.target.CustomTarget;
import com.bumptech.glide.request.target.Target;
import com.bumptech.glide.request.transition.Transition;

import org.chromium.base.Callback;

/**
 * Music Browser: a song's cover for one place on the screen. The printed sleeve shows at once and
 * the picture takes its place, so a cover is never empty and never changes its size.
 */
final class FairCovers {
    private final Context mContext;
    private final int mSide;
    private final Callback<Drawable> mShow;

    private Target<Bitmap> mLoading;
    private String mShown;

    FairCovers(Context context, int sidePx, Callback<Drawable> show) {
        // Not tied to a screen: the next song's cover, or clear(), ends a load.
        mContext = context;
        mSide = Math.max(1, sidePx);
        mShow = show;
    }

    /** {@code cover} is a file or an address; empty for none. */
    void show(String title, String artist, String cover) {
        String wanted = title + "\n" + artist + "\n" + cover;
        if (wanted.equals(mShown)) return;
        mShown = wanted;
        stop();
        mShow.onResult(new FairSleeveDrawable(mContext, title, artist));
        if (cover.isEmpty()) return;
        mLoading =
                new CustomTarget<Bitmap>(mSide, mSide) {
                    @Override
                    public void onResourceReady(
                            Bitmap picture, Transition<? super Bitmap> transition) {
                        mShow.onResult(new BitmapDrawable(mContext.getResources(), picture));
                    }

                    @Override
                    public void onLoadCleared(Drawable placeholder) {}
                };
        Glide.with(mContext.getApplicationContext())
                .asBitmap()
                .load(cover)
                .centerCrop()
                // Its colour is read.
                .disallowHardwareConfig()
                .into(mLoading);
    }

    void show(FairSong song) {
        show(song.title, song.artist, song.cover);
    }

    void clear() {
        mShown = null;
        stop();
    }

    private void stop() {
        if (mLoading == null) return;
        Glide.with(mContext.getApplicationContext()).clear(mLoading);
        mLoading = null;
    }

    static int averageColor(Drawable cover) {
        if (cover instanceof FairSleeveDrawable) return ((FairSleeveDrawable) cover).averageColor();
        Bitmap picture = ((BitmapDrawable) cover).getBitmap();
        Bitmap one = Bitmap.createScaledBitmap(picture, 1, 1, /* filter= */ true);
        return one.getPixel(0, 0);
    }
}
