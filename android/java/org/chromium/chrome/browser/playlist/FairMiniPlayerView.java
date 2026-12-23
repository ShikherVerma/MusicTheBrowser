/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.media3.common.Player;

import org.chromium.chrome.R;

/**
 * Music Browser: the small player above the address in Browse and at the end of Music. It shows the
 * library's song, or in Music the one a page plays. Always {@link #HEIGHT_DP} high. The iPhone
 * app's FairMiniPlayer.
 */
final class FairMiniPlayerView extends FrameLayout
        implements Player.Listener, FairPageSong.Listener {
    private static final int CARD_DP = 66;
    private static final int TOP_DP = 6;
    private static final int BOTTOM_DP = 8;
    static final int HEIGHT_DP = CARD_DP + TOP_DP + BOTTOM_DP;

    private static final float MAXIMUM_TEXT_SCALE = 1.35f;
    private static final long PROGRESS_MS = 500;

    private final FairPlayer mPlayer;

    /** Null in Browse, where the page itself shows its song. */
    private final FairPageSong mPage;

    private final FairRecordView mRecord;
    private final TextView mTitle;
    private final TextView mCredit;
    private final LinearLayout mSong;
    private final ImageButton mPlay;
    private final ImageButton mNext;
    private final ProgressLine mProgress;
    private final Runnable mFollow = this::followProgress;

    FairMiniPlayerView(Context context, boolean showsPage, Runnable openPlayer, Runnable openPage) {
        super(context);
        mPlayer = FairPlayer.get(context);
        mPage = showsPage ? FairPageSong.get() : null;
        int side = FairStyle.dp(context, 10);
        setPadding(side, FairStyle.dp(context, TOP_DP), side, FairStyle.dp(context, BOTTOM_DP));
        setClipToPadding(false);

        FrameLayout card = new FrameLayout(context);
        card.setBackground(
                FairStyle.outline(context, R.color.fair_raised, R.color.fair_line, 1, 18));
        card.setElevation(FairStyle.dp(context, 5));
        // The page or the list below must not get its taps.
        card.setClickable(true);
        card.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        addView(card, new LayoutParams(FairStyle.match(), FairStyle.match()));

        LinearLayout row = FairStyle.row(context);
        row.setPaddingRelative(FairStyle.dp(context, 10), 0, FairStyle.dp(context, 6), 0);
        card.addView(row, new LayoutParams(FairStyle.match(), FairStyle.match()));

        mSong = FairStyle.row(context);
        mRecord = new FairRecordView(context, 46, FairRecordDrawable.BUTTON_LABEL);
        mSong.addView(mRecord);
        LinearLayout words = FairStyle.column(context);
        mTitle = FairStyle.oneLine(FairStyle.serifText(context, 17, R.color.fair_ink));
        FairStyle.capped(mTitle, 17, MAXIMUM_TEXT_SCALE);
        mCredit = FairStyle.oneLine(FairStyle.text(context, 14, R.color.fair_ink_secondary));
        FairStyle.capped(mCredit, 14, MAXIMUM_TEXT_SCALE);
        words.addView(mTitle, FairStyle.below(context, 0));
        words.addView(mCredit, FairStyle.below(context, 1));
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 11));
        mSong.addView(words, rest);
        mSong.setOnClickListener(
                view -> {
                    if (isPageShown()) {
                        openPage.run();
                    } else {
                        openPlayer.run();
                    }
                });
        row.addView(mSong, new LinearLayout.LayoutParams(0, FairStyle.match(), 1));

        mPlay =
                FairStyle.iconButton(
                        context, R.drawable.fair_ic_play, R.string.fair_play, R.color.fair_ink);
        mPlay.setPadding(side, side, side, side);
        mPlay.setOnClickListener(
                view -> {
                    if (isPageShown()) {
                        mPage.toggle();
                    } else {
                        mPlayer.togglePlaying();
                    }
                });
        row.addView(mPlay, FairStyle.square(context, 48));
        mNext =
                FairStyle.iconButton(
                        context, R.drawable.fair_ic_next, R.string.fair_next, R.color.fair_ink);
        mNext.setPadding(side, side, side, side);
        mNext.setOnClickListener(
                view -> {
                    if (isPageShown()) {
                        mPage.next();
                    } else {
                        mPlayer.next();
                    }
                });
        row.addView(mNext, FairStyle.square(context, 48));

        mProgress = new ProgressLine(context);
        LayoutParams line = new LayoutParams(FairStyle.match(), FairStyle.dp(context, 2));
        line.gravity = Gravity.BOTTOM;
        line.setMargins(FairStyle.dp(context, 18), 0, FairStyle.dp(context, 18), 1);
        card.addView(mProgress, line);
        refresh();
    }

    boolean isPageShown() {
        return mPage != null && mPage.isShown();
    }

    /** Whether there is a song to show at all. */
    boolean hasSong() {
        return isPageShown() || mPlayer.song() != null;
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        mPlayer.player().addListener(this);
        if (mPage != null) mPage.addListener(this);
        refresh();
    }

    @Override
    protected void onDetachedFromWindow() {
        mPlayer.player().removeListener(this);
        if (mPage != null) mPage.removeListener(this);
        removeCallbacks(mFollow);
        super.onDetachedFromWindow();
    }

    @Override
    public void onEvents(Player player, Player.Events events) {
        refresh();
    }

    @Override
    public void onPageSongChanged() {
        refresh();
    }

    void refresh() {
        if (isPageShown()) {
            show(mPage.title(), mPage.credit(), mPage.cover(), mPage.isPlaying());
            setNext(mPage.hasNext());
            mProgress.setVisibility(INVISIBLE);
            removeCallbacks(mFollow);
            return;
        }
        FairSong song = mPlayer.song();
        if (song == null) return;
        boolean isPlaying = mPlayer.wantsToPlay();
        String credit = song.artist;
        if (credit == null && !isPlaying) {
            credit = getContext().getString(R.string.fair_player_paused);
        }
        show(song.title, credit, song.cover, isPlaying);
        setNext(mPlayer.player().hasNextMediaItem());
        mProgress.setVisibility(VISIBLE);
        followProgress();
    }

    private void show(String title, String credit, String cover, boolean isPlaying) {
        mRecord.show(title, credit, cover);
        mRecord.setSpinning(isPlaying);
        mTitle.setText(title);
        mCredit.setText(credit);
        mCredit.setVisibility(credit == null || credit.isEmpty() ? GONE : VISIBLE);
        FairStyle.asButton(
                mSong,
                credit == null || credit.isEmpty()
                        ? title
                        : getContext().getString(R.string.fair_song_row, title, credit));
        FairStyle.setIcon(
                mPlay,
                isPlaying ? R.drawable.fair_ic_pause : R.drawable.fair_ic_play,
                isPlaying ? R.string.fair_pause : R.string.fair_play);
    }

    private void setNext(boolean isPossible) {
        mNext.setEnabled(isPossible);
        mNext.setAlpha(isPossible ? 1 : 0.3f);
    }

    private void followProgress() {
        removeCallbacks(mFollow);
        mProgress.setShare(mPlayer.progress());
        if (mPlayer.player().isPlaying() && isAttachedToWindow()) {
            postDelayed(mFollow, PROGRESS_MS);
        }
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        super.onMeasure(
                widthSpec,
                MeasureSpec.makeMeasureSpec(
                        FairStyle.dp(getContext(), HEIGHT_DP), MeasureSpec.EXACTLY));
    }

    /** How much of the song has played, along the card's lower edge. */
    private static final class ProgressLine extends View {
        private final Paint mPaint = new Paint();
        private final int mTrack;
        private final int mPlayed;
        private float mShare;

        ProgressLine(Context context) {
            super(context);
            mTrack = context.getColor(R.color.fair_line);
            mPlayed = context.getColor(R.color.fair_accent);
        }

        void setShare(float share) {
            if (mShare == share) return;
            mShare = share;
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            mPaint.setColor(mTrack);
            canvas.drawRect(0, 0, getWidth(), getHeight(), mPaint);
            mPaint.setColor(mPlayed);
            float played = getWidth() * mShare;
            if (getLayoutDirection() == LAYOUT_DIRECTION_RTL) {
                canvas.drawRect(getWidth() - played, 0, getWidth(), getHeight(), mPaint);
            } else {
                canvas.drawRect(0, 0, played, getHeight(), mPaint);
            }
        }
    }
}
