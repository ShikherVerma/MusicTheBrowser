/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.Gravity;
import android.view.View;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairLibrary.FairPlaylist;

/** Music Browser: one of the user's playlists: four of its covers, its name and its songs. */
final class FairPlaylistRowView extends LinearLayout {
    private static final int COVER_DP = 52;

    private final LinearLayout mCovers;
    private final TextView mName;
    private final TextView mCount;
    private final Paint mDivider = new Paint();

    FairPlaylistRowView(Context context) {
        super(context);
        setGravity(Gravity.CENTER_VERTICAL);
        int side = FairStyle.dp(context, 20);
        int above = FairStyle.dp(context, 10);
        setPadding(side, above, side, above);
        setBackground(FairStyle.rowRipple(context));
        mDivider.setColor(context.getColor(R.color.fair_line));

        mCovers = FairStyle.column(context);
        mCovers.setBackground(FairStyle.fill(context, R.color.fair_chip, 4));
        mCovers.setClipToOutline(true);
        addView(mCovers, FairStyle.square(context, COVER_DP));

        LinearLayout words = FairStyle.column(context);
        mName = FairStyle.oneLine(FairStyle.serifText(context, 18, R.color.fair_ink));
        mCount = FairStyle.text(context, 13.5f, R.color.fair_ink_secondary);
        words.addView(mName, FairStyle.below(context, 0));
        words.addView(mCount, FairStyle.below(context, 1));
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 14));
        addView(words, rest);
        ImageView open =
                FairStyle.icon(context, R.drawable.fair_ic_forward, R.color.fair_ink_secondary);
        addView(open, FairStyle.square(context, 22));
    }

    void show(FairPlaylist playlist) {
        Context context = getContext();
        FairLibrary library = FairLibrary.get(context);
        mCovers.removeAllViews();
        FairSong first =
                playlist.songs.isEmpty() ? null : library.song(playlist.songs.get(0));
        // Four covers, or one until there are four.
        boolean isSingle = first != null && playlist.songs.size() < 4;
        if (isSingle) {
            FairSleeveView cover = new FairSleeveView(context, COVER_DP, 0);
            cover.show(first);
            mCovers.addView(cover);
        }
        for (int row = 0; row < 2 && !isSingle; row++) {
            LinearLayout pair = FairStyle.row(context);
            for (int i = 2 * row; i < Math.min(2 * row + 2, playlist.songs.size()); i++) {
                FairSong song = library.song(playlist.songs.get(i));
                if (song == null) continue;
                FairSleeveView cover = new FairSleeveView(context, COVER_DP / 2f, 0);
                cover.show(song);
                pair.addView(cover);
            }
            mCovers.addView(
                    pair,
                    new LinearLayout.LayoutParams(
                            FairStyle.match(), FairStyle.dp(context, COVER_DP / 2f)));
        }
        mName.setText(playlist.name);
        mCount.setText(FairStyle.numbers(FairMusic.songs(context, playlist.songs.size())));
        FairStyle.asButton(
                this,
                context.getString(R.string.fair_song_row, playlist.name, mCount.getText()));
    }

    @Override
    protected void dispatchDraw(Canvas canvas) {
        super.dispatchDraw(canvas);
        int side = FairStyle.dp(getContext(), 20);
        int line = Math.max(1, FairStyle.dp(getContext(), 1));
        canvas.drawRect(side, getHeight() - line, getWidth() - side, getHeight(), mDivider);
    }
}
