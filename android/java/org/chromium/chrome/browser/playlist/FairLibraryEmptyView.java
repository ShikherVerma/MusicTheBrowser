/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;

import org.chromium.chrome.R;

/** Music Browser: Music before the first song: what to do, and how it works. */
final class FairLibraryEmptyView extends LinearLayout {
    FairLibraryEmptyView(Context context, Runnable onFindMusic, Runnable onPlaySample) {
        super(context);
        setOrientation(VERTICAL);
        int side = FairStyle.dp(context, 20);
        setPadding(side, FairStyle.dp(context, 20), side, side);

        FairSleeveView sleeve = new FairSleeveView(context, 112);
        sleeve.show(context.getString(R.string.fair_mode_music), null, "");
        addView(sleeve);
        addView(
                FairStyle.heading(context, R.string.fair_music_empty_title, 29),
                FairStyle.below(context, 20));
        addView(
                FairStyle.text(
                        context, R.string.fair_music_empty_body, 16, R.color.fair_ink_secondary),
                FairStyle.below(context, 4));

        View find =
                FairStyle.pill(
                        context,
                        R.string.fair_music_empty_find,
                        R.drawable.fair_ic_search,
                        /* isFilled= */ true,
                        /* iconFirst= */ false,
                        16,
                        50);
        find.setOnClickListener(view -> onFindMusic.run());
        addView(find, button(22));

        LinearLayout sample = FairStyle.row(context);
        sample.setMinimumHeight(FairStyle.dp(context, 48));
        sample.setBackground(FairStyle.ripple(context, null));
        sample.addView(
                FairStyle.icon(context, R.drawable.fair_ic_play, R.color.fair_accent),
                FairStyle.square(context, 19));
        TextView words =
                FairStyle.text(context, R.string.fair_home_sample, 16, R.color.fair_accent);
        LinearLayout.LayoutParams rest =
                new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        rest.setMarginStart(FairStyle.dp(context, 6));
        sample.addView(words, rest);
        FairStyle.asButton(sample, words.getText());
        sample.setOnClickListener(view -> onPlaySample.run());
        addView(sample, button(8));

        TextView how =
                FairStyle.medium(
                        FairStyle.text(context, R.string.fair_music_how, 14.5f, R.color.fair_ink));
        how.setAccessibilityHeading(true);
        addView(how, FairStyle.below(context, 34));
        addStep(R.drawable.fair_ic_play, R.string.fair_music_how_1);
        addStep(R.drawable.fair_ic_check, R.string.fair_music_how_2);
        addStep(R.drawable.fair_ic_offline, R.string.fair_music_how_3);
    }

    private LinearLayout.LayoutParams button(int topDp) {
        LinearLayout.LayoutParams place =
                new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        place.topMargin = FairStyle.dp(getContext(), topDp);
        return place;
    }

    private void addStep(@DrawableRes int image, @StringRes int step) {
        Context context = getContext();
        LinearLayout row = FairStyle.row(context);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.addView(
                FairStyle.icon(context, image, R.color.fair_ink_secondary),
                FairStyle.square(context, 20));
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 16));
        row.addView(FairStyle.text(context, step, 15, R.color.fair_ink_secondary), rest);
        addView(row, FairStyle.below(context, 15));
    }
}
