/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;

import org.chromium.chrome.R;

import java.util.Arrays;
import java.util.List;

/**
 * Music Browser: the top of Music and of a playlist: its name, Shuffle and Play all, one line about
 * its songs, and the notices that have something to say.
 */
final class FairLibraryHeaderView extends LinearLayout {
    interface Listener {
        void onPlayAll(boolean shuffled);

        void onUnlockClicked();

        void onFirstSongClosed();

        void onUnlockedClosed();
    }

    static final class Look {
        String mTitle = "";
        boolean mIsLibrary;

        /** Empty in an empty library, whose own words say more. */
        String mSummary = "";

        boolean mHasPlayButtons;
        boolean mIsNearLimit;
        boolean mIsOffline;
        boolean mIsFirstSong;
        boolean mIsUnlocked;

        private List<Object> parts() {
            return Arrays.asList(
                    mTitle,
                    mIsLibrary,
                    mSummary,
                    mHasPlayButtons,
                    mIsNearLimit,
                    mIsOffline,
                    mIsFirstSong,
                    mIsUnlocked);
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

    private static final int SIDE_DP = 20;
    private static final int GAP_DP = 12;

    private final LinearLayout mTop;
    private final TextView mTitle;
    private final LinearLayout mPlayButtons;
    private final TextView mSummary;
    private final TextView mUnlock;
    private final View mFirstSong;
    private final View mUnlocked;
    private final View mOffline;

    FairLibraryHeaderView(Context context, Listener listener) {
        super(context);
        setOrientation(VERTICAL);
        int side = FairStyle.dp(context, SIDE_DP);
        setPadding(side, FairStyle.dp(context, 2), side, FairStyle.dp(context, 18));

        mTop = FairStyle.row(context);
        mTitle = FairStyle.serifText(context, 42, R.color.fair_ink);
        FairStyle.capped(mTitle, 42, 1.6f);
        mTitle.setAccessibilityHeading(true);
        mPlayButtons = FairStyle.row(context);
        View shuffle =
                pill(R.string.fair_music_shuffle, R.drawable.fair_ic_shuffle, false);
        shuffle.setOnClickListener(view -> listener.onPlayAll(/* shuffled= */ true));
        View play = pill(R.string.fair_music_play_all, R.drawable.fair_ic_play, true);
        play.setOnClickListener(view -> listener.onPlayAll(/* shuffled= */ false));
        mPlayButtons.addView(shuffle);
        LinearLayout.LayoutParams second =
                new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        second.setMarginStart(FairStyle.dp(context, 8));
        mPlayButtons.addView(play, second);
        mTop.addView(mTitle, FairStyle.rest());
        mTop.addView(mPlayButtons);
        addView(mTop, FairStyle.below(context, 0));

        LinearLayout line = FairStyle.row(context);
        mSummary = FairStyle.text(context, 14.5f, R.color.fair_ink_secondary);
        line.addView(mSummary, FairStyle.rest());
        mUnlock =
                FairStyle.medium(
                        FairStyle.text(context, R.string.fair_music_unlock, 15, R.color.fair_accent));
        mUnlock.setGravity(Gravity.CENTER);
        mUnlock.setMinHeight(FairStyle.dp(context, 48));
        mUnlock.setMinWidth(FairStyle.dp(context, 48));
        mUnlock.setBackground(FairStyle.ripple(context, null));
        FairStyle.asButton(mUnlock, mUnlock.getText());
        mUnlock.setOnClickListener(view -> listener.onUnlockClicked());
        line.addView(mUnlock);
        addView(line, FairStyle.below(context, 4));

        mFirstSong =
                notice(
                        R.drawable.fair_ic_check,
                        R.string.fair_music_first_title,
                        R.string.fair_music_first_body,
                        listener::onFirstSongClosed);
        mUnlocked =
                notice(
                        R.drawable.fair_ic_check,
                        0,
                        R.string.fair_music_unlocked,
                        listener::onUnlockedClosed);
        mOffline =
                notice(R.drawable.fair_ic_offline, 0, R.string.fair_music_offline, null);
        addView(mFirstSong, FairStyle.below(context, 14));
        addView(mUnlocked, FairStyle.below(context, 14));
        addView(mOffline, FairStyle.below(context, 14));
    }

    private View pill(@StringRes int label, @DrawableRes int image, boolean isFilled) {
        return FairStyle.pill(getContext(), label, image, isFilled, /* iconFirst= */ true, 15, 44);
    }

    /**
     * The buttons stand beside the title when both fit on the screen's width, else below it, and
     * below each other when even they don't. Known from the words alone.
     */
    private void arrange(Look look) {
        Context context = getContext();
        int room =
                FairStyle.dp(
                        context,
                        context.getResources().getConfiguration().screenWidthDp - 2 * SIDE_DP);
        mPlayButtons.setOrientation(HORIZONTAL);
        int any = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED);
        mPlayButtons.measure(any, any);
        int buttons = mPlayButtons.getMeasuredWidth();
        int title = (int) Math.ceil(mTitle.getPaint().measureText(look.mTitle));
        boolean fits = title + FairStyle.dp(context, GAP_DP) + buttons <= room;
        boolean stacks = look.mHasPlayButtons && !fits;

        mTop.setOrientation(stacks ? VERTICAL : HORIZONTAL);
        mTop.setGravity(stacks ? Gravity.START : Gravity.CENTER_VERTICAL);
        mTitle.setLayoutParams(stacks ? FairStyle.below(context, 0) : FairStyle.rest());
        LinearLayout.LayoutParams place =
                new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        place.topMargin = stacks ? FairStyle.dp(context, 10) : 0;
        mPlayButtons.setLayoutParams(place);

        boolean isColumn = buttons > room;
        mPlayButtons.setOrientation(isColumn ? VERTICAL : HORIZONTAL);
        mPlayButtons.setGravity(isColumn ? Gravity.START : Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams second =
                (LinearLayout.LayoutParams) mPlayButtons.getChildAt(1).getLayoutParams();
        second.setMarginStart(isColumn ? 0 : FairStyle.dp(context, 8));
        second.topMargin = isColumn ? FairStyle.dp(context, 8) : 0;
    }

    void show(Look look) {
        mTitle.setText(look.mTitle);
        arrange(look);
        mPlayButtons.setVisibility(look.mHasPlayButtons ? VISIBLE : GONE);
        mSummary.setText(FairStyle.numbers(look.mSummary));
        mSummary.setVisibility(look.mSummary.isEmpty() ? GONE : VISIBLE);
        mUnlock.setVisibility(look.mIsNearLimit ? VISIBLE : GONE);
        mFirstSong.setVisibility(look.mIsFirstSong ? VISIBLE : GONE);
        mUnlocked.setVisibility(look.mIsUnlocked ? VISIBLE : GONE);
        mOffline.setVisibility(look.mIsOffline ? VISIBLE : GONE);
    }

    /** {@code title} 0 for none, {@code onClose} null for one that goes by itself. */
    private View notice(
            @DrawableRes int image, @StringRes int title, @StringRes int body, Runnable onClose) {
        Context context = getContext();
        LinearLayout card = FairStyle.row(context);
        card.setBackground(
                FairStyle.outline(context, R.color.fair_raised, R.color.fair_line, 1, 14));
        card.setMinimumHeight(FairStyle.dp(context, 48));
        card.setPaddingRelative(
                FairStyle.dp(context, 14),
                0,
                onClose == null ? FairStyle.dp(context, 14) : 0,
                0);
        card.addView(
                FairStyle.icon(context, image, R.color.fair_accent),
                FairStyle.square(context, 20));
        LinearLayout words = FairStyle.column(context);
        int above = FairStyle.dp(context, 10);
        words.setPadding(0, above, 0, above);
        if (title != 0) {
            words.addView(
                    FairStyle.medium(FairStyle.text(context, title, 15, R.color.fair_ink)),
                    FairStyle.below(context, 0));
        }
        words.addView(
                FairStyle.text(context, body, 14, R.color.fair_ink_secondary),
                FairStyle.below(context, 0));
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 12));
        card.addView(words, rest);
        if (onClose != null) {
            ImageButton close =
                    FairStyle.iconButton(
                            context,
                            R.drawable.fair_ic_close,
                            R.string.fair_common_close,
                            R.color.fair_ink_secondary);
            int inset = FairStyle.dp(context, 14);
            close.setPadding(inset, inset, inset, inset);
            close.setOnClickListener(view -> onClose.run());
            card.addView(close, FairStyle.square(context, 48));
        }
        return card;
    }
}
