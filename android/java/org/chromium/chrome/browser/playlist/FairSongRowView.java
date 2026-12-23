/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.text.SpannableStringBuilder;
import android.view.MotionEvent;
import android.view.View;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.core.view.ViewCompat;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairLibrary.KeepState;

import java.text.NumberFormat;
import java.util.Arrays;
import java.util.List;

/** Music Browser: a song in a list. The iPhone app's PlaylistItemView. */
final class FairSongRowView extends LinearLayout {
    /** What a row does; the row says which song it shows with {@link #song}. */
    interface Listener {
        void onSongClicked(FairSongRowView row);

        void onMoreClicked(FairSongRowView row, View button);

        default void onDragStarted(FairSongRowView row) {}

        /** For TalkBack: one place up or down. */
        default void onMoveBy(FairSongRowView row, int places) {}
    }

    /** All a row shows; two equal ones look the same. */
    static final class Look {
        final FairSong mSong;
        final KeepState mState;
        final int mPercent;
        boolean mIsOffline;
        boolean mIsCurrent;
        boolean mIsPlaying;
        boolean mIsEditing;
        boolean mIsSelected;
        boolean mCanMove;

        Look(FairLibrary library, FairSong song) {
            mSong = song;
            mState = library.stateOf(song);
            mPercent = library.percentOf(song.id);
        }

        /** Without a copy and without a connection there is nothing to play. */
        boolean isUnplayable() {
            return mIsOffline && mState != KeepState.KEPT;
        }

        private List<Object> parts() {
            return Arrays.asList(
                    mSong.title,
                    mSong.artist,
                    mSong.cover,
                    mSong.length(),
                    mState,
                    mPercent,
                    mIsOffline,
                    mIsCurrent,
                    mIsPlaying,
                    mIsEditing,
                    mIsSelected,
                    mCanMove);
        }

        @Override
        public boolean equals(Object other) {
            return other instanceof Look && parts().equals(((Look) other).parts());
        }

        @Override
        public int hashCode() {
            return parts().hashCode();
        }
    }

    private final Listener mListener;
    private final ImageView mCheck;
    private final FairSleeveView mCover;
    private final TextView mTitle;
    private final TextView mLine;
    private final ImageView mBars;
    private final ImageButton mMore;
    private final ImageView mHandle;
    private final Paint mDivider = new Paint();

    private Look mLook;
    private int mMoveUp = View.NO_ID;
    private int mMoveDown = View.NO_ID;

    FairSongRowView(Context context, Listener listener) {
        super(context);
        mListener = listener;
        setGravity(android.view.Gravity.CENTER_VERTICAL);
        setMinimumHeight(FairStyle.dp(context, 67));
        int above = FairStyle.dp(context, 8);
        setPaddingRelative(FairStyle.dp(context, 20), above, FairStyle.dp(context, 6), above);
        setBackground(FairStyle.rowRipple(context));
        mDivider.setColor(context.getColor(R.color.fair_line));

        mCheck = FairStyle.icon(context, R.drawable.fair_ic_unselected, R.color.fair_accent);
        LinearLayout.LayoutParams check = FairStyle.square(context, 24);
        check.setMarginEnd(FairStyle.dp(context, 14));
        addView(mCheck, check);

        mCover = new FairSleeveView(context, 50);
        addView(mCover);

        LinearLayout words = FairStyle.column(context);
        mTitle = FairStyle.oneLine(FairStyle.serifText(context, 17, R.color.fair_ink));
        mLine = FairStyle.oneLine(FairStyle.text(context, 14, R.color.fair_ink_secondary));
        words.addView(mTitle, FairStyle.below(context, 0));
        words.addView(mLine, FairStyle.below(context, 1));
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 15));
        rest.setMarginEnd(FairStyle.dp(context, 8));
        addView(words, rest);

        mBars = FairStyle.icon(context, R.drawable.fair_ic_bars, R.color.fair_accent);
        addView(mBars, FairStyle.square(context, 20));

        mMore =
                FairStyle.iconButton(
                        context,
                        R.drawable.fair_ic_more,
                        R.string.fair_music_more,
                        R.color.fair_ink_secondary);
        int inset = FairStyle.dp(context, 14);
        mMore.setPadding(inset, inset, inset, inset);
        mMore.setOnClickListener(view -> mListener.onMoreClicked(this, mMore));
        addView(mMore, FairStyle.square(context, 48));

        mHandle =
                FairStyle.icon(context, R.drawable.fair_ic_drag, R.color.fair_ink_secondary);
        int handle = FairStyle.dp(context, 12);
        mHandle.setPadding(handle, handle, handle, handle);
        mHandle.setOnTouchListener(
                (view, event) -> {
                    if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
                        mListener.onDragStarted(this);
                    }
                    return false;
                });
        addView(mHandle, FairStyle.square(context, 48));

        setOnClickListener(view -> mListener.onSongClicked(this));
    }

    FairSong song() {
        return mLook.mSong;
    }

    Look look() {
        return mLook;
    }

    void show(Look look) {
        mLook = look;
        Context context = getContext();
        FairSong song = look.mSong;
        mCover.show(song);
        mTitle.setText(song.title);
        mTitle.setTextColor(
                context.getColor(look.mIsCurrent ? R.color.fair_accent : R.color.fair_ink));
        CharSequence line = lineOf(look);
        mLine.setText(line);
        mLine.setTextColor(
                context.getColor(
                        look.mState == KeepState.NOT_KEPT && !look.mIsOffline
                                ? R.color.fair_accent
                                : R.color.fair_ink_secondary));
        mLine.setVisibility(line.length() == 0 ? GONE : VISIBLE);

        float strength = look.isUnplayable() ? 0.5f : 1;
        mCover.setAlpha(strength);
        mTitle.setAlpha(strength);

        mBars.setVisibility(look.mIsCurrent && look.mIsPlaying && !look.mIsEditing ? VISIBLE : GONE);
        mMore.setVisibility(look.mIsEditing ? GONE : VISIBLE);
        mHandle.setVisibility(look.mIsEditing && look.mCanMove ? VISIBLE : GONE);
        mCheck.setVisibility(look.mIsEditing ? VISIBLE : GONE);
        mCheck.setImageResource(
                look.mIsSelected ? R.drawable.fair_ic_selected : R.drawable.fair_ic_unselected);
        mCheck.setImageTintList(
                ColorStateList.valueOf(
                        context.getColor(
                                look.mIsSelected
                                        ? R.color.fair_accent
                                        : R.color.fair_ink_secondary)));
        describe(look, line);
    }

    private CharSequence lineOf(Look look) {
        Context context = getContext();
        if (look.mState == KeepState.KEEPING) {
            return FairStyle.numbers(
                    context.getString(
                            R.string.fair_row_keeping,
                            NumberFormat.getPercentInstance().format(look.mPercent / 100.0)));
        }
        if (look.isUnplayable()) return context.getString(R.string.fair_row_needs_internet);
        if (look.mState == KeepState.NOT_KEPT) return context.getString(R.string.fair_row_failed);
        SpannableStringBuilder line = new SpannableStringBuilder();
        if (look.mSong.artist != null) line.append(look.mSong.artist);
        String length = look.mSong.length();
        if (!length.isEmpty()) {
            if (line.length() > 0) line.append(" · ");
            line.append(FairStyle.numbers(length));
        }
        return line;
    }

    private void describe(Look look, CharSequence line) {
        Context context = getContext();
        String title =
                look.mIsCurrent && look.mIsPlaying
                        ? context.getString(R.string.fair_song_playing, look.mSong.title)
                        : look.mSong.title;
        if (look.mIsEditing) title = context.getString(R.string.fair_select, look.mSong.title);
        setContentDescription(
                line.length() == 0
                        ? title
                        : context.getString(R.string.fair_song_row, title, line));
        setSelected(look.mIsEditing && look.mIsSelected);
        mTitle.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        mLine.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        mMore.setContentDescription(
                context.getString(
                        R.string.fair_song_row,
                        context.getString(R.string.fair_music_more),
                        look.mSong.title));

        boolean canMove = look.mIsEditing && look.mCanMove;
        if (canMove == (mMoveUp != View.NO_ID)) return;
        if (canMove) {
            mMoveUp = addMove(R.string.fair_move_up, -1);
            mMoveDown = addMove(R.string.fair_move_down, 1);
        } else {
            ViewCompat.removeAccessibilityAction(this, mMoveUp);
            ViewCompat.removeAccessibilityAction(this, mMoveDown);
            mMoveUp = View.NO_ID;
            mMoveDown = View.NO_ID;
        }
    }

    private int addMove(int label, int places) {
        return ViewCompat.addAccessibilityAction(
                this,
                getContext().getString(label),
                (view, arguments) -> {
                    mListener.onMoveBy(this, places);
                    return true;
                });
    }

    @Override
    protected void dispatchDraw(Canvas canvas) {
        super.dispatchDraw(canvas);
        int side = FairStyle.dp(getContext(), 20);
        canvas.drawRect(
                side,
                getHeight() - Math.max(1, FairStyle.dp(getContext(), 1)),
                getWidth() - side,
                getHeight(),
                mDivider);
    }
}
