/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.SweepGradient;
import android.graphics.drawable.Drawable;
import android.os.SystemClock;

import org.chromium.chrome.R;

/**
 * Music Browser: a record with a cover as its label (the iPhone app's FairRecord). It turns while
 * its song plays, unless animations are off on the phone.
 */
final class FairRecordDrawable extends Drawable {
    static final float BUTTON_LABEL = 0.42f;
    static final float COVER_LABEL = 0.34f;

    private static final int DISC = 0xff1b1714;
    private static final int HOLE = 0xfff2ede3;
    private static final float DEGREES_PER_MS = 0.09f;
    private static final long FRAME_MS = 33;

    private final float mLabelScale;
    private final int mEmptyLabel;
    private final float mDensity;
    private final Paint mPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint mSheen = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path mLabelShape = new Path();
    private final Runnable mNextFrame = this::invalidateSelf;

    private Drawable mLabel;
    private float mAngle;
    private boolean mIsSpinning;
    private long mLastFrame;

    FairRecordDrawable(Context context, float labelScale) {
        mLabelScale = labelScale;
        mEmptyLabel = context.getColor(R.color.fair_accent);
        mDensity = context.getResources().getDisplayMetrics().density;
    }

    /** Null for the plain label of an empty library. */
    void setLabel(Drawable cover) {
        mLabel = cover;
        invalidateSelf();
    }

    void setSpinning(boolean spinning) {
        if (mIsSpinning == spinning) return;
        mIsSpinning = spinning;
        mLastFrame = 0;
        unscheduleSelf(mNextFrame);
        invalidateSelf();
    }

    @Override
    public boolean setVisible(boolean visible, boolean restart) {
        boolean changed = super.setVisible(visible, restart);
        if (visible) {
            invalidateSelf();
        } else {
            unscheduleSelf(mNextFrame);
            mLastFrame = 0;
        }
        return changed;
    }

    @Override
    protected void onBoundsChange(Rect bounds) {
        int clear = Color.TRANSPARENT;
        mSheen.setShader(
                new SweepGradient(
                        bounds.exactCenterX(),
                        bounds.exactCenterY(),
                        new int[] {clear, 0x29ffffff, clear, clear, 0x1cffffff, clear, clear},
                        new float[] {0, 0.14f, 0.22f, 0.57f, 0.63f, 0.7f, 1}));
        float radius = Math.min(bounds.width(), bounds.height()) * mLabelScale / 2;
        mLabelShape.reset();
        mLabelShape.addCircle(
                bounds.exactCenterX(), bounds.exactCenterY(), radius, Path.Direction.CW);
    }

    @Override
    public void draw(Canvas canvas) {
        turn();
        Rect bounds = getBounds();
        float x = bounds.exactCenterX();
        float y = bounds.exactCenterY();
        float radius = Math.min(bounds.width(), bounds.height()) / 2f;
        float label = radius * mLabelScale;
        canvas.save();
        canvas.rotate(mAngle, x, y);

        mPaint.setStyle(Paint.Style.FILL);
        mPaint.setColor(DISC);
        canvas.drawCircle(x, y, radius, mPaint);
        mPaint.setStyle(Paint.Style.STROKE);
        mPaint.setStrokeWidth(Math.max(1, 0.6f * mDensity));
        mPaint.setColor(0x17ffffff);
        for (float groove = label + 3 * mDensity;
                groove < radius - 1.5f * mDensity;
                groove += 3 * mDensity) {
            canvas.drawCircle(x, y, groove, mPaint);
        }
        canvas.drawCircle(x, y, radius, mSheen);

        if (mLabel == null) {
            mPaint.setStyle(Paint.Style.FILL);
            mPaint.setColor(mEmptyLabel);
            canvas.drawCircle(x, y, label, mPaint);
        } else {
            canvas.save();
            canvas.clipPath(mLabelShape);
            mLabel.setBounds(
                    Math.round(x - label),
                    Math.round(y - label),
                    Math.round(x + label),
                    Math.round(y + label));
            mLabel.draw(canvas);
            canvas.restore();
        }
        mPaint.setStyle(Paint.Style.FILL);
        mPaint.setColor(HOLE);
        canvas.drawCircle(x, y, Math.max(1.5f * mDensity, radius * 0.06f), mPaint);
        canvas.restore();
    }

    private void turn() {
        if (!mIsSpinning || !isVisible() || !ValueAnimator.areAnimatorsEnabled()) return;
        long now = SystemClock.uptimeMillis();
        if (mLastFrame != 0) {
            mAngle = (mAngle + (now - mLastFrame) * DEGREES_PER_MS) % 360;
        }
        mLastFrame = now;
        unscheduleSelf(mNextFrame);
        scheduleSelf(mNextFrame, now + FRAME_MS);
    }

    @Override
    public void setAlpha(int alpha) {}

    @Override
    public void setColorFilter(ColorFilter filter) {}

    @Override
    public int getOpacity() {
        return PixelFormat.TRANSLUCENT;
    }
}
