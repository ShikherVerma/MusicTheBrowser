/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;

import com.bumptech.glide.Glide;
import com.bumptech.glide.request.target.CustomTarget;
import com.bumptech.glide.request.target.Target;
import com.bumptech.glide.request.transition.Transition;

import org.chromium.base.Callback;
import org.chromium.base.ContextUtils;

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
        Glide.with(ContextUtils.getApplicationContext())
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
        Glide.with(ContextUtils.getApplicationContext()).clear(mLoading);
        mLoading = null;
    }

    static int averageColor(Drawable cover) {
        if (cover instanceof FairSleeveDrawable) return ((FairSleeveDrawable) cover).averageColor();
        Bitmap picture = ((BitmapDrawable) cover).getBitmap();
        int width = picture.getWidth();
        int[] pixels = new int[width * picture.getHeight()];
        picture.getPixels(pixels, 0, width, 0, 0, width, picture.getHeight());
        long red = 0;
        long green = 0;
        long blue = 0;
        for (int pixel : pixels) {
            red += Color.red(pixel);
            green += Color.green(pixel);
            blue += Color.blue(pixel);
        }
        int count = pixels.length;
        return Color.rgb((int) (red / count), (int) (green / count), (int) (blue / count));
    }
}
