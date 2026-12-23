/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.text.TextPaint;
import android.text.TextUtils;

import java.util.Locale;

/**
 * Music Browser: the printed sleeve of a song without a picture (the iPhone app's FairSleeve): its
 * first letter over a coloured band, and its name when there is room. Its sizes follow the sleeve,
 * not the phone's text size.
 */
final class FairSleeveDrawable extends Drawable {
    /** From this size on the song's name is printed too. */
    private static final int NAMED_DP = 88;

    private final String mTitle;
    private final String mArtist;
    private final String mMark;
    private final Typeface mSerif;
    private final Typeface mMarkFont;
    private final float mDensity;
    private final Paint mPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final TextPaint mText = new TextPaint(Paint.ANTI_ALIAS_FLAG);

    FairSleeveDrawable(Context context, String title, String artist) {
        mTitle = title;
        mArtist = artist == null ? "" : artist.toUpperCase(Locale.getDefault());
        mMark = FairSleevePalette.mark(title);
        mSerif = FairStyle.serif(context);
        mMarkFont = Typeface.create(mSerif, Typeface.ITALIC);
        mDensity = context.getResources().getDisplayMetrics().density;
    }

    @Override
    public void draw(Canvas canvas) {
        Rect bounds = getBounds();
        float side = Math.min(bounds.width(), bounds.height());
        if (side <= 0) return;
        canvas.save();
        canvas.clipRect(bounds);
        canvas.translate(bounds.left, bounds.top);
        mPaint.setColor(FairSleevePalette.paper(mTitle));
        canvas.drawRect(0, 0, bounds.width(), bounds.height(), mPaint);
        mPaint.setColor(FairSleevePalette.band(mTitle));
        float band = side * 0.62f;
        canvas.drawRect(
                0, band, bounds.width(), band + Math.max(2 * mDensity, side * 0.06f), mPaint);

        mText.setColor(FairSleevePalette.INK);
        mText.setTypeface(mMarkFont);
        // The font may have no italic of its own.
        mText.setTextSkewX(mMarkFont.isItalic() ? 0 : -0.2f);
        mText.setTextSize(side * 0.6f);
        canvas.drawText(mMark, side * 0.09f, side * 0.53f, mText);
        mText.setTextSkewX(0);
        if (side >= NAMED_DP * mDensity) drawName(canvas, side);
        canvas.restore();
    }

    private void drawName(Canvas canvas, float side) {
        float left = side * 0.09f;
        float room = side - 2 * left;
        float bottom = side * 0.92f;
        if (!mArtist.isEmpty()) {
            mText.setTypeface(Typeface.DEFAULT);
            mText.setTextSize(side * 0.065f);
            mText.setAlpha(153);
            canvas.drawText(fitted(mArtist, room), left, bottom, mText);
            mText.setAlpha(255);
            bottom -= side * 0.085f;
        }
        mText.setTypeface(mSerif);
        mText.setTextSize(side * 0.105f);
        // A longer title gets smaller letters first.
        float needed = mText.measureText(mTitle);
        if (needed > room) mText.setTextSize(side * 0.105f * Math.max(0.7f, room / needed * 0.99f));
        canvas.drawText(fitted(mTitle, room), left, bottom, mText);
    }

    private String fitted(String text, float room) {
        return TextUtils.ellipsize(text, mText, room, TextUtils.TruncateAt.END).toString();
    }

    @Override
    public void setAlpha(int alpha) {}

    @Override
    public void setColorFilter(ColorFilter filter) {}

    @Override
    public int getOpacity() {
        return PixelFormat.OPAQUE;
    }

    /** The colour a picture gives its surroundings. */
    int averageColor() {
        return FairSleevePalette.paper(mTitle) | Color.BLACK;
    }
}
