/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Typeface;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.TextUtils;
import android.text.style.AbsoluteSizeSpan;
import android.text.style.ForegroundColorSpan;
import android.text.style.TypefaceSpan;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.ColorRes;
import androidx.annotation.StringRes;

import org.chromium.chrome.R;

import java.util.Locale;

/**
 * Music Browser: the ticket that comes out of the Music button: "Kept in Music" with the song, or
 * why a song isn't kept. The iPhone app's FairKeptToast.
 */
final class FairTicketView extends FrameLayout {
    private static final int NOTCH_HEIGHT_DP = 11;
    private static final int NOTCH_WIDTH_DP = 20;

    /** From the card's end to the notch: its tip points at the middle of the button. */
    private static final int NOTCH_END_DP = 18;

    private static final long SHOWN_MS = 5000;
    private static final long KEPT_SHOWN_MS = 2500;
    private static final long MOVE_MS = 200;

    private final LinearLayout mCard;
    private final Path mNotch = new Path();
    private final Paint mPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Runnable mHide = this::hide;
    private final Runnable mOnHidden;

    FairTicketView(Context context, Runnable onHidden) {
        super(context);
        mOnHidden = onHidden;
        int side = FairStyle.dp(context, 12);
        setPadding(side, FairStyle.dp(context, 8), side, FairStyle.dp(context, NOTCH_HEIGHT_DP));
        setClipToPadding(false);
        setClipChildren(false);
        setWillNotDraw(false);
        mCard = FairStyle.row(context);
        mCard.setMinimumHeight(FairStyle.dp(context, 64));
        int inner = FairStyle.dp(context, 9);
        mCard.setPadding(inner, inner, inner, inner);
        mCard.setBackground(
                FairStyle.outline(context, R.color.fair_raised, R.color.fair_line, 1, 14));
        mCard.setElevation(FairStyle.dp(context, 6));
        addView(mCard, new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.wrap()));
        setVisibility(GONE);
    }

    void showKept(FairSong song) {
        Context context = getContext();
        String kept = context.getString(R.string.fair_toast_kept);
        TextView label = FairStyle.text(context, 12, R.color.fair_accent);
        FairStyle.capped(FairStyle.medium(FairStyle.oneLine(label)), 12, 1.6f);
        label.setText(kept.toUpperCase(Locale.getDefault()));
        label.setLetterSpacing(0.1f);
        TextView name = FairStyle.oneLine(FairStyle.text(context, 16, R.color.fair_ink_secondary));
        FairStyle.capped(name, 16, 1.6f);
        name.setText(nameOf(song, name.getTextSize() * 19 / 16));
        show(
                song.title,
                song.artist,
                song.cover,
                label,
                name,
                null,
                KEPT_SHOWN_MS,
                kept + ", " + song.title);
        // News only: what is under it stays in reach.
        mCard.setClickable(false);
    }

    private CharSequence nameOf(FairSong song, float titlePx) {
        SpannableStringBuilder name = new SpannableStringBuilder(song.title);
        int end = name.length();
        Typeface serif = FairStyle.serif(getContext());
        name.setSpan(new TypefaceSpan(serif), 0, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        name.setSpan(
                new AbsoluteSizeSpan(Math.round(titlePx)), 0, end, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        name.setSpan(
                new ForegroundColorSpan(getContext().getColor(R.color.fair_ink)),
                0,
                end,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        if (song.artist != null) name.append(" · ").append(song.artist);
        return name;
    }

    /** {@code action} and {@code onAction} 0 and null when there is nothing to do about it. */
    void showMessage(
            String songTitle,
            @StringRes int message,
            @ColorRes int colour,
            @StringRes int detail,
            @StringRes int action,
            Runnable onAction) {
        Context context = getContext();
        TextView label = FairStyle.text(context, message, 15, colour);
        FairStyle.capped(FairStyle.medium(label), 15, 1.6f);
        label.setMaxLines(4);
        label.setEllipsize(TextUtils.TruncateAt.END);
        TextView line = FairStyle.text(context, detail, 14, R.color.fair_ink_secondary);
        FairStyle.capped(line, 14, 1.6f);
        line.setMaxLines(4);
        line.setEllipsize(TextUtils.TruncateAt.END);
        TextView button = null;
        if (onAction != null) {
            button = FairStyle.text(context, action, 16, R.color.fair_accent);
            FairStyle.capped(FairStyle.medium(button), 16, 1.6f);
            button.setGravity(Gravity.CENTER);
            button.setMinWidth(FairStyle.dp(context, 48));
            button.setMinHeight(FairStyle.dp(context, 48));
            button.setPadding(FairStyle.dp(context, 8), 0, FairStyle.dp(context, 8), 0);
            button.setBackground(FairStyle.ripple(context, null));
            button.setOnClickListener(
                    view -> {
                        hide();
                        onAction.run();
                    });
            FairStyle.asButton(button, button.getText());
        }
        show(
                songTitle,
                null,
                "",
                label,
                line,
                button,
                SHOWN_MS,
                label.getText() + ". " + line.getText());
        // A tap puts it away.
        mCard.setOnClickListener(view -> hide());
    }

    /** Else it goes below them: a long word for it would leave them no room. */
    private boolean fitsBesideWords(View button) {
        int any = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
        button.measure(any, any);
        int screen = getContext().getResources().getConfiguration().screenWidthDp;
        return button.getMeasuredWidth() <= FairStyle.dp(getContext(), screen * 0.3f);
    }

    private void show(
            String title,
            String artist,
            String cover,
            View label,
            View line,
            View button,
            long forMs,
            String spoken) {
        Context context = getContext();
        boolean isNew = getVisibility() != VISIBLE;
        animate().cancel();
        removeCallbacks(mHide);
        mCard.removeAllViews();
        FairSleeveView sleeve = new FairSleeveView(context, 44);
        sleeve.show(title, artist, cover);
        mCard.addView(sleeve);
        LinearLayout words = FairStyle.column(context);
        words.addView(label, FairStyle.below(context, 0));
        words.addView(line, FairStyle.below(context, 1));
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 12));
        mCard.addView(words, rest);
        if (button != null) {
            if (fitsBesideWords(button)) {
                mCard.addView(button);
            } else {
                words.addView(
                        button,
                        new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap()));
            }
        }
        setVisibility(VISIBLE);
        if (isNew) {
            setAlpha(0);
            setTranslationY(FairStyle.dp(context, 24));
        }
        animate().alpha(1).translationY(0).setDuration(MOVE_MS).withEndAction(null);
        announceForAccessibility(spoken);
        postDelayed(mHide, forMs);
    }


    void hide() {
        removeCallbacks(mHide);
        if (getVisibility() != VISIBLE) return;
        animate()
                .alpha(0)
                .translationY(FairStyle.dp(getContext(), 24))
                .setDuration(MOVE_MS)
                .withEndAction(this::hideNow);
    }

    void hideNow() {
        animate().cancel();
        removeCallbacks(mHide);
        if (getVisibility() != VISIBLE) return;
        setVisibility(GONE);
        mCard.removeAllViews();
        mOnHidden.run();
    }

    @Override
    protected void onSizeChanged(int width, int height, int oldWidth, int oldHeight) {
        super.onSizeChanged(width, height, oldWidth, oldHeight);
        Context context = getContext();
        float notch = FairStyle.dp(context, NOTCH_WIDTH_DP);
        float end = FairStyle.dp(context, NOTCH_END_DP) + getPaddingRight();
        boolean isRtl = getLayoutDirection() == ViewGroup.LAYOUT_DIRECTION_RTL;
        float left = isRtl ? end : width - end - notch;
        float top = height - getPaddingBottom() - FairStyle.dp(context, 1);
        mNotch.reset();
        mNotch.moveTo(left, top);
        mNotch.lineTo(left + notch, top);
        mNotch.lineTo(left + notch / 2, top + FairStyle.dp(context, NOTCH_HEIGHT_DP));
        mNotch.close();
    }

    @Override
    protected void dispatchDraw(Canvas canvas) {
        super.dispatchDraw(canvas);
        mPaint.setColor(getContext().getColor(R.color.fair_raised));
        canvas.drawPath(mNotch, mPaint);
    }
}
