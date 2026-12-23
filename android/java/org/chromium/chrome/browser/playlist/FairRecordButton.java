/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.view.View;

import androidx.appcompat.widget.TooltipCompat;

import org.chromium.chrome.R;

import java.text.NumberFormat;
import java.util.Objects;

/**
 * Music Browser: the button beside the address that opens Music: a record with the cover of what
 * plays, or of the newest song. A ring fills while a song is being kept, and a tag counts the songs
 * kept since Music was last open. The iPhone app's FairMusicButton.
 */
public final class FairRecordButton extends View {
    public static final int SIDE_DP = 56;
    private static final int RECORD_DP = 46;
    private static final int MOST_COUNTED = 99;

    private final FairRecordDrawable mRecord;
    private final FairCovers mCovers;
    private final Paint mPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final float mDensity;

    private String mCover = "";
    private int mPercent = -1;
    private int mNewSongs;

    public FairRecordButton(Context context) {
        super(context);
        mDensity = context.getResources().getDisplayMetrics().density;
        mRecord = new FairRecordDrawable(context, FairRecordDrawable.BUTTON_LABEL);
        mRecord.setCallback(this);
        mCovers =
                new FairCovers(
                        context,
                        Math.round(RECORD_DP * mDensity * FairRecordDrawable.BUTTON_LABEL),
                        mRecord::setLabel);
        setClickable(true);
        setFocusable(true);
        setBackground(FairStyle.ripple(context, null));
        TooltipCompat.setTooltipText(this, context.getString(R.string.fair_mode_music));
        describe();
    }

    void show(String title, String artist, String cover) {
        mCover = title + "\n" + cover;
        mCovers.show(title, artist, cover);
    }

    /** The empty library's plain record. */
    void showNothing() {
        mCover = "";
        mCovers.clear();
        mRecord.setLabel(null);
    }

    void setSpinning(boolean spinning) {
        mRecord.setSpinning(spinning);
    }

    /** 0 to 100 while a song is being kept, else -1. */
    void setKeeping(int percent) {
        if (mPercent == percent) return;
        mPercent = percent;
        invalidate();
    }

    void setNewSongs(int count) {
        if (mNewSongs == count) return;
        mNewSongs = count;
        describe();
        invalidate();
    }

    /** What the picture Chromium scrolls instead of the bar has to be taken again for. */
    public int stateForSnapshot() {
        return Objects.hash(mCover, mPercent >= 0, mNewSongs);
    }

    private void describe() {
        String music = getContext().getString(R.string.fair_mode_music);
        setContentDescription(
                mNewSongs == 0
                        ? music
                        : music + ", " + getContext().getString(R.string.fair_mode_music_badge_a11y));
    }

    @Override
    public CharSequence getAccessibilityClassName() {
        return android.widget.Button.class.getName();
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        int side = Math.round(SIDE_DP * mDensity);
        setMeasuredDimension(side, side);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        int record = Math.round(RECORD_DP * mDensity);
        int edge = (getWidth() - record) / 2;
        mRecord.setBounds(edge, edge, edge + record, edge + record);
        mRecord.draw(canvas);
        if (mPercent >= 0) drawRing(canvas);
        if (mNewSongs > 0) drawTag(canvas);
    }

    private void drawRing(Canvas canvas) {
        float width = 2.5f * mDensity;
        float edge = 2 * mDensity;
        mPaint.setStyle(Paint.Style.STROKE);
        mPaint.setStrokeWidth(width);
        mPaint.setStrokeCap(Paint.Cap.ROUND);
        mPaint.setColor(getContext().getColor(R.color.fair_line));
        canvas.drawArc(edge, edge, getWidth() - edge, getHeight() - edge, 0, 360, false, mPaint);
        mPaint.setColor(getContext().getColor(R.color.fair_accent));
        float swept = 3.6f * Math.max(2, mPercent);
        canvas.drawArc(
                edge, edge, getWidth() - edge, getHeight() - edge, -90, swept, false, mPaint);
    }

    private void drawTag(Canvas canvas) {
        String text = "+" + NumberFormat.getInstance().format(Math.min(MOST_COUNTED, mNewSongs));
        mPaint.setStyle(Paint.Style.FILL);
        mPaint.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        mPaint.setTextSize(12 * mDensity);
        float height = 20 * mDensity;
        float width = Math.max(height, mPaint.measureText(text) + 11 * mDensity);
        boolean isRtl = getLayoutDirection() == LAYOUT_DIRECTION_RTL;
        float left = isRtl ? 0 : getWidth() - width;
        mPaint.setColor(getContext().getColor(R.color.fair_paper));
        canvas.drawRoundRect(left, 0, left + width, height, height / 2, height / 2, mPaint);
        float edge = 2 * mDensity;
        mPaint.setColor(getContext().getColor(R.color.fair_accent));
        canvas.drawRoundRect(
                left + edge,
                edge,
                left + width - edge,
                height - edge,
                height / 2,
                height / 2,
                mPaint);
        mPaint.setColor(0xffffffff);
        Paint.FontMetrics font = mPaint.getFontMetrics();
        canvas.drawText(
                text,
                left + (width - mPaint.measureText(text)) / 2,
                height / 2 - (font.ascent + font.descent) / 2,
                mPaint);
    }

    @Override
    protected boolean verifyDrawable(Drawable who) {
        return who == mRecord || super.verifyDrawable(who);
    }

    @Override
    public void onVisibilityAggregated(boolean isVisible) {
        super.onVisibilityAggregated(isVisible);
        mRecord.setVisible(isVisible, /* restart= */ false);
    }
}
