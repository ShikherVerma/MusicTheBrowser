/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.ColorRes;

import org.chromium.base.Callback;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairMixes.Mix;

import java.util.List;

/** Music Browser: the mixes made from the library, as cards with three of their covers. */
final class FairMixesView extends LinearLayout {
    private static final int CARD_DP = 172;
    private static final int COVER_DP = 68;
    private static final int[] TOPS_DP = {10, 1, 10};
    private static final int[] DEGREES = {-8, 0, 7};

    private final LinearLayout mCards;
    private final Callback<Mix> mOnClick;

    FairMixesView(Context context, Callback<Mix> onClick) {
        super(context);
        mOnClick = onClick;
        setOrientation(VERTICAL);
        int side = FairStyle.dp(context, 20);
        setPadding(0, FairStyle.dp(context, 28), 0, 0);

        LinearLayout top =
                FairStyle.isLargeText(context)
                        ? FairStyle.column(context)
                        : FairStyle.row(context);
        top.setPadding(side, 0, side, 0);
        TextView heading = FairStyle.heading(context, R.string.fair_music_mixes, 23);
        top.addView(
                heading,
                FairStyle.isLargeText(context) ? FairStyle.below(context, 0) : FairStyle.rest());
        top.addView(
                FairStyle.text(
                        context, R.string.fair_music_mixes_note, 13.5f, R.color.fair_ink_secondary));
        addView(top, FairStyle.below(context, 0));

        mCards = new LinearLayout(context);
        // One with a title of two lines makes the others as high.
        mCards.setBaselineAligned(false);
        mCards.setPadding(side, 0, side, 0);
        HorizontalScrollView scroll = new HorizontalScrollView(context);
        scroll.setHorizontalScrollBarEnabled(false);
        scroll.addView(mCards);
        addView(scroll, FairStyle.below(context, 12));
    }

    static String title(Context context, Mix mix) {
        switch (mix.kind) {
            case AFTER_DARK:
                return context.getString(R.string.fair_music_mix_after_dark);
            case THIS_WEEK:
                return context.getString(R.string.fair_music_mix_this_week);
            case ARTIST:
            default:
                return mix.artist;
        }
    }

    private static @ColorRes int tint(Mix mix) {
        switch (mix.kind) {
            case AFTER_DARK:
                return R.color.fair_mix_dark;
            case THIS_WEEK:
                return R.color.fair_mix_week;
            case ARTIST:
            default:
                return R.color.fair_mix_artist;
        }
    }

    void show(List<Mix> mixes) {
        mCards.removeAllViews();
        for (Mix mix : mixes) {
            LinearLayout.LayoutParams place =
                    new LinearLayout.LayoutParams(
                            FairStyle.dp(getContext(), CARD_DP), FairStyle.match());
            if (mCards.getChildCount() > 0) place.setMarginStart(FairStyle.dp(getContext(), 12));
            mCards.addView(card(mix), place);
        }
    }

    private View card(Mix mix) {
        Context context = getContext();
        FairLibrary library = FairLibrary.get(context);
        LinearLayout card = FairStyle.column(context);
        int side = FairStyle.dp(context, 14);
        card.setPadding(side, side, side, FairStyle.dp(context, 12));
        card.setBackground(FairStyle.ripple(context, FairStyle.fill(context, tint(mix), 18)));

        FrameLayout covers = new FrameLayout(context);
        covers.setClipChildren(false);
        for (int i = 0; i < Math.min(DEGREES.length, mix.songIds.size()); i++) {
            FairSong song = library.song(mix.songIds.get(i));
            if (song == null) continue;
            FairSleeveView cover = new FairSleeveView(context, COVER_DP);
            cover.show(song);
            cover.setElevation(FairStyle.dp(context, 3));
            cover.setRotation(DEGREES[i]);
            FrameLayout.LayoutParams place =
                    new FrameLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
            place.gravity = Gravity.TOP | Gravity.START;
            place.setMarginStart(FairStyle.dp(context, 8 + 33 * i));
            place.topMargin = FairStyle.dp(context, TOPS_DP[i]);
            covers.addView(cover, place);
        }
        card.addView(
                covers,
                new LinearLayout.LayoutParams(FairStyle.match(), FairStyle.dp(context, 88)));

        TextView title = FairStyle.serifText(context, 19, R.color.fair_ink);
        title.setMaxLines(2);
        title.setEllipsize(TextUtils.TruncateAt.END);
        title.setText(title(context, mix));
        card.addView(title, FairStyle.below(context, 9));
        TextView count = FairStyle.text(context, 13.5f, R.color.fair_ink_secondary);
        count.setText(FairStyle.numbers(FairMusic.songs(context, mix.songIds.size())));
        card.addView(count, FairStyle.below(context, 2));
        FairStyle.asButton(
                card,
                context.getString(R.string.fair_song_row, title.getText(), count.getText()));
        card.setOnClickListener(view -> mOnClick.onResult(mix));
        return card;
    }
}
