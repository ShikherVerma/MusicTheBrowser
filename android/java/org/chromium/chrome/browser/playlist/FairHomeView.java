/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;
import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;

import org.chromium.chrome.R;

import java.util.ArrayList;
import java.util.List;

/**
 * Music Browser: Home. The first time it shows the idea and one song to tap; once songs are kept it
 * shows them. The tiles search the web either way. The iPhone app's FairHomeView.
 */
public final class FairHomeView extends LinearLayout implements FairLibrary.Listener {
    private static final int MOST = 8;
    private static final int SIDE_DP = 20;
    private static final int COVER_DP = 112;
    private static final int TILE_GAP_DP = 12;

    /** The drawing's own size; a narrow phone gets a smaller one. */
    private static final int DRAWING_WIDTH_DP = 372;

    private static final int DRAWING_HEIGHT_DP = 122;

    /** Kinds of music with songs that can be kept. */
    private static final int[] TILES = {
        R.string.fair_home_tile_piano,
        R.string.fair_home_tile_jazz,
        R.string.fair_home_tile_lofi,
        R.string.fair_home_tile_classical_guitar,
        R.string.fair_home_tile_film_scores,
        R.string.fair_home_tile_choir,
    };

    private final Activity mActivity;
    private final FairLibrary mLibrary;

    /** What shows now, as text; null before the library was read. */
    private List<String> mShown;

    public FairHomeView(Activity activity) {
        super(activity);
        mActivity = activity;
        mLibrary = FairLibrary.get(activity);
        setOrientation(VERTICAL);
        setBackgroundColor(activity.getColor(R.color.fair_paper));
        setPadding(0, FairStyle.dp(activity, 22), 0, FairStyle.dp(activity, 24));
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        mLibrary.addListener(this);
        refresh();
    }

    @Override
    protected void onDetachedFromWindow() {
        mLibrary.removeListener(this);
        super.onDetachedFromWindow();
    }

    @Override
    public void onLibraryChanged() {
        refresh();
    }

    /** Nothing shows until it is known whether songs are kept: the wrong Home never flashes up. */
    private void refresh() {
        if (!mLibrary.isRead()) return;
        List<FairSong> songs = FairMusic.lately(mLibrary, MOST);
        List<String> shows = new ArrayList<>();
        for (FairSong song : songs) {
            shows.add(song.id + "\n" + song.title + "\n" + song.artist + "\n" + song.cover);
        }
        if (shows.equals(mShown)) return;
        mShown = shows;
        removeAllViews();
        boolean isFirstRun = songs.isEmpty();
        if (isFirstRun) {
            addView(drawing(), side(0));
        } else {
            addKeptLately(songs);
        }
        addTitle(isFirstRun);
        addTiles(isFirstRun);
    }

    private LinearLayout.LayoutParams side(int topDp) {
        LinearLayout.LayoutParams place = FairStyle.below(getContext(), topDp);
        int side = FairStyle.dp(getContext(), SIDE_DP);
        place.setMarginStart(side);
        place.setMarginEnd(side);
        return place;
    }

    // ---- The first time ----

    private View drawing() {
        Context context = getContext();
        int room = context.getResources().getConfiguration().screenWidthDp - 2 * SIDE_DP;
        float scale = Math.min(1, (float) room / DRAWING_WIDTH_DP);
        LinearLayout drawing = new LinearLayout(context);
        addPart(drawing, R.drawable.fair_home_page, 156 * scale);
        drawing.addView(new View(context), new LinearLayout.LayoutParams(0, 1, 1));
        addPart(drawing, R.drawable.fair_home_arrow, 28 * scale);
        drawing.addView(new View(context), new LinearLayout.LayoutParams(0, 1, 1));
        addPart(drawing, R.drawable.fair_home_kept, 116 * scale);
        LinearLayout frame = new LinearLayout(context);
        frame.addView(
                drawing,
                new LinearLayout.LayoutParams(
                        FairStyle.dp(context, DRAWING_WIDTH_DP * scale),
                        FairStyle.dp(context, DRAWING_HEIGHT_DP * scale)));
        frame.setContentDescription(context.getString(R.string.fair_home_illustration_a11y));
        return frame;
    }

    private void addPart(LinearLayout drawing, @DrawableRes int image, float widthDp) {
        ImageView part = new ImageView(getContext());
        part.setImageResource(image);
        part.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        drawing.addView(
                part,
                new LinearLayout.LayoutParams(
                        FairStyle.dp(getContext(), widthDp), FairStyle.match()));
    }

    private void addTitle(boolean isFirstRun) {
        Context context = getContext();
        addView(
                FairStyle.text(
                        context, R.string.fair_home_overline, 13, R.color.fair_ink_secondary),
                side(isFirstRun ? 34 : 50));
        TextView title = FairStyle.heading(context, R.string.fair_home_title, 33);
        FairStyle.capped(title, 33, 1.6f);
        addView(title, side(4));
        if (!isFirstRun) return;
        addView(
                FairStyle.text(context, R.string.fair_home_body, 16, R.color.fair_ink_secondary),
                side(6));
        View sample =
                FairStyle.pill(
                        context,
                        R.string.fair_home_sample,
                        R.drawable.fair_ic_play,
                        /* isFilled= */ true,
                        /* iconFirst= */ false,
                        16,
                        50);
        sample.setOnClickListener(view -> FairPages.playSample(context));
        LinearLayout.LayoutParams place = side(20);
        place.width = FairStyle.wrap();
        addView(sample, place);
    }

    // ---- Later ----

    private void addKeptLately(List<FairSong> songs) {
        Context context = getContext();
        LinearLayout top = FairStyle.row(context);
        top.setPaddingRelative(
                FairStyle.dp(context, SIDE_DP), 0, FairStyle.dp(context, 8), 0);
        top.addView(FairStyle.heading(context, R.string.fair_home_kept, 23), FairStyle.rest());
        LinearLayout all = FairStyle.row(context);
        all.setMinimumHeight(FairStyle.dp(context, 48));
        all.setPadding(FairStyle.dp(context, 8), 0, FairStyle.dp(context, 8), 0);
        all.setBackground(FairStyle.ripple(context, null));
        TextView words =
                FairStyle.text(context, R.string.fair_home_all_music, 16, R.color.fair_accent);
        all.addView(words);
        all.addView(
                FairStyle.icon(context, R.drawable.fair_ic_forward, R.color.fair_accent),
                FairStyle.square(context, 22));
        FairStyle.asButton(all, words.getText());
        all.setOnClickListener(view -> PlaylistHostActivity.open(mActivity));
        top.addView(all);
        addView(top, FairStyle.below(context, 0));

        LinearLayout row = new LinearLayout(context);
        int side = FairStyle.dp(context, SIDE_DP);
        row.setPadding(side, 0, side, 0);
        for (FairSong song : songs) {
            LinearLayout.LayoutParams place =
                    new LinearLayout.LayoutParams(
                            FairStyle.dp(context, COVER_DP), FairStyle.wrap());
            if (row.getChildCount() > 0) place.setMarginStart(FairStyle.dp(context, 16));
            row.addView(song(song), place);
        }
        HorizontalScrollView scroll = new HorizontalScrollView(context);
        scroll.setHorizontalScrollBarEnabled(false);
        scroll.addView(row);
        addView(scroll, FairStyle.below(context, 5));
    }

    private View song(FairSong song) {
        Context context = getContext();
        LinearLayout column = FairStyle.column(context);
        FairSleeveView cover = new FairSleeveView(context, COVER_DP);
        cover.show(song);
        column.addView(cover);
        TextView title = FairStyle.oneLine(FairStyle.serifText(context, 16, R.color.fair_ink));
        title.setText(song.title);
        column.addView(title, FairStyle.below(context, 9));
        TextView artist =
                FairStyle.oneLine(FairStyle.text(context, 14, R.color.fair_ink_secondary));
        artist.setText(song.artist == null ? "" : song.artist);
        column.addView(artist, FairStyle.below(context, 0));
        FairStyle.asButton(
                column,
                song.artist == null
                        ? song.title
                        : context.getString(R.string.fair_song_row, song.title, song.artist));
        column.setOnClickListener(view -> FairMusic.playFromLately(mActivity, song.id));
        return column;
    }

    // ---- Always ----

    private void addTiles(boolean isFirstRun) {
        Context context = getContext();
        addView(
                FairStyle.heading(
                        context,
                        isFirstRun
                                ? R.string.fair_home_start_first_run
                                : R.string.fair_home_start_returning,
                        21),
                side(isFirstRun ? 32 : 26));
        int columns = FairStyle.isLargeText(context) ? 1 : 2;
        for (int i = 0; i < TILES.length; i += columns) {
            LinearLayout row = new LinearLayout(context);
            for (int j = 0; j < columns; j++) {
                LinearLayout.LayoutParams place =
                        new LinearLayout.LayoutParams(0, FairStyle.match(), 1);
                if (j > 0) place.setMarginStart(FairStyle.dp(context, TILE_GAP_DP));
                row.addView(tile(TILES[i + j]), place);
            }
            addView(row, side(TILE_GAP_DP));
        }
    }

    private View tile(@StringRes int kind) {
        Context context = getContext();
        LinearLayout tile = FairStyle.row(context);
        tile.setMinimumHeight(FairStyle.dp(context, 52));
        int side = FairStyle.dp(context, 15);
        int above = FairStyle.dp(context, 8);
        tile.setPadding(side, above, side, above);
        tile.setGravity(Gravity.CENTER_VERTICAL);
        tile.setBackground(
                FairStyle.ripple(context, FairStyle.fill(context, R.color.fair_chip, 14)));
        TextView words = FairStyle.text(context, kind, 15, R.color.fair_ink);
        tile.addView(words, FairStyle.rest());
        tile.addView(
                FairStyle.icon(context, R.drawable.fair_ic_search, R.color.fair_ink_secondary),
                FairStyle.square(context, 20));
        FairStyle.asButton(
                tile,
                context.getString(
                        R.string.fair_song_row,
                        words.getText(),
                        context.getString(R.string.fair_home_tile_a11y_hint)));
        tile.setOnClickListener(
                view ->
                        FairPages.search(
                                context,
                                context.getString(R.string.fair_home_tile_query, words.getText())));
        return tile;
    }
}
