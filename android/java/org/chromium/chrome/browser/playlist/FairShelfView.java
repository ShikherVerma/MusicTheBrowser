/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.chromium.base.Callback;
import org.chromium.chrome.R;

import java.util.ArrayList;
import java.util.List;

/**
 * Music Browser: "Kept lately": the newest covers in front of their records, on a wooden shelf. The
 * covers slide along the shelf; it stays.
 */
final class FairShelfView extends LinearLayout {
    private static final int COVER_DP = 146;
    private static final int GAP_DP = 26;
    private static final int TOP_DP = 10;
    private static final int SHELF_DP = 9;

    private final LinearLayout mCovers;
    private final Callback<FairSong> mOnClick;
    private List<FairSong> mSongs = new ArrayList<>();

    FairShelfView(Context context, Runnable onSeeAll, Callback<FairSong> onClick) {
        super(context);
        mOnClick = onClick;
        setOrientation(VERTICAL);
        setClipChildren(false);

        LinearLayout top = FairStyle.row(context);
        int side = FairStyle.dp(context, 20);
        top.setPaddingRelative(side, 0, FairStyle.dp(context, 8), 0);
        top.addView(
                FairStyle.heading(context, R.string.fair_music_kept_lately, 23), FairStyle.rest());
        TextView seeAll =
                FairStyle.medium(
                        FairStyle.text(
                                context, R.string.fair_music_see_all, 15, R.color.fair_accent));
        seeAll.setGravity(Gravity.CENTER);
        seeAll.setMinHeight(FairStyle.dp(context, 48));
        seeAll.setPadding(FairStyle.dp(context, 12), 0, FairStyle.dp(context, 12), 0);
        seeAll.setBackground(FairStyle.ripple(context, null));
        seeAll.setOnClickListener(view -> onSeeAll.run());
        FairStyle.asButton(seeAll, seeAll.getText());
        top.addView(seeAll);
        addView(top, FairStyle.below(context, 0));

        FrameLayout stage = new FrameLayout(context);
        View shelf = new View(context);
        shelf.setBackgroundColor(context.getColor(R.color.fair_shelf));
        shelf.setElevation(FairStyle.dp(context, 3));
        FrameLayout.LayoutParams edge =
                new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.dp(context, SHELF_DP));
        edge.topMargin = FairStyle.dp(context, TOP_DP + COVER_DP);
        stage.addView(shelf, edge);

        mCovers = new LinearLayout(context);
        mCovers.setPaddingRelative(side, FairStyle.dp(context, TOP_DP), side, 0);
        mCovers.setClipToPadding(false);
        mCovers.setClipChildren(false);
        HorizontalScrollView scroll = new HorizontalScrollView(context);
        scroll.setHorizontalScrollBarEnabled(false);
        scroll.setClipToPadding(false);
        // Above the shelf, whose shadow would fall on the titles.
        scroll.setElevation(FairStyle.dp(context, 4));
        scroll.setOutlineProvider(null);
        scroll.addView(mCovers);
        stage.addView(
                scroll, new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.wrap()));
        addView(stage, FairStyle.below(context, 0));
    }

    /** Songs whose cover or title changed are made again; the others stay as they are. */
    void show(List<FairSong> songs) {
        List<FairSong> before = mSongs;
        mSongs = new ArrayList<>(songs);
        for (int i = 0; i < songs.size(); i++) {
            if (i < before.size() && looksTheSame(before.get(i), songs.get(i))) continue;
            if (i < mCovers.getChildCount()) mCovers.removeViewAt(i);
            mCovers.addView(song(songs.get(i)), i, place(i));
        }
        while (mCovers.getChildCount() > songs.size()) {
            mCovers.removeViewAt(mCovers.getChildCount() - 1);
        }
    }

    private static boolean looksTheSame(FairSong a, FairSong b) {
        return a.id.equals(b.id)
                && a.cover.equals(b.cover)
                && a.title.equals(b.title)
                && java.util.Objects.equals(a.artist, b.artist);
    }

    private LinearLayout.LayoutParams place(int index) {
        LinearLayout.LayoutParams place =
                new LinearLayout.LayoutParams(
                        FairStyle.dp(getContext(), COVER_DP), FairStyle.wrap());
        if (index > 0) place.setMarginStart(FairStyle.dp(getContext(), GAP_DP));
        return place;
    }

    private View song(FairSong song) {
        Context context = getContext();
        LinearLayout column = FairStyle.column(context);
        column.setClipChildren(false);
        column.setClipToPadding(false);

        FrameLayout standing = new FrameLayout(context);
        standing.setClipChildren(false);
        FairRecordView record =
                new FairRecordView(context, COVER_DP * 0.92f, FairRecordDrawable.COVER_LABEL);
        record.show(song.title, song.artist, song.cover);
        FrameLayout.LayoutParams behind =
                new FrameLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        behind.setMarginStart(FairStyle.dp(context, COVER_DP * 0.18f));
        behind.topMargin = FairStyle.dp(context, COVER_DP * 0.04f);
        standing.addView(record, behind);
        FairSleeveView cover = new FairSleeveView(context, COVER_DP);
        cover.setElevation(FairStyle.dp(context, 6));
        cover.show(song);
        standing.addView(cover);
        column.addView(
                standing,
                new LinearLayout.LayoutParams(
                        FairStyle.match(), FairStyle.dp(context, COVER_DP)));

        TextView title = FairStyle.oneLine(FairStyle.serifText(context, 17, R.color.fair_ink));
        title.setText(song.title);
        // Room for the shelf.
        column.addView(title, FairStyle.below(context, 20));
        TextView artist =
                FairStyle.oneLine(FairStyle.text(context, 13.5f, R.color.fair_ink_secondary));
        artist.setText(song.artist == null ? "" : song.artist);
        column.addView(artist, FairStyle.below(context, 1));
        FairStyle.asButton(
                column,
                song.artist == null
                        ? song.title
                        : context.getString(R.string.fair_song_row, song.title, song.artist));
        column.setOnClickListener(view -> mOnClick.onResult(song));
        return column;
    }
}
