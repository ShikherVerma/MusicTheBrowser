/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.media3.common.Player;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.bottomsheet.BottomSheetDialog;

import org.chromium.chrome.R;
import org.chromium.net.NetworkChangeNotifier;

import java.util.ArrayList;
import java.util.List;

/** Music Browser: all of Up next, from the song that plays on, in the order it plays. */
final class FairQueueSheet {
    static void show(Context context) {
        BottomSheetDialog dialog = new BottomSheetDialog(context);
        LinearLayout column = FairStyle.column(context);
        TextView heading = FairStyle.heading(context, R.string.fair_player_up_next, 23);
        int side = FairStyle.dp(context, 20);
        heading.setPadding(side, side, side, FairStyle.dp(context, 8));
        column.addView(heading, FairStyle.below(context, 0));
        RecyclerView list = new RecyclerView(context);
        list.setLayoutManager(new LinearLayoutManager(context));
        Songs songs = new Songs(context, dialog::dismiss);
        list.setAdapter(songs);
        list.setItemAnimator(null);
        list.setClipToPadding(false);
        list.setPadding(0, 0, 0, side);
        column.addView(
                list, new LinearLayout.LayoutParams(FairStyle.match(), FairStyle.wrap()));
        dialog.setContentView(column);
        FairSheet.style(dialog, R.color.fair_paper);
        FairLibrary library = FairLibrary.get(context);
        Player player = FairPlayer.get(context).player();
        player.addListener(songs);
        library.addListener(songs);
        dialog.setOnDismissListener(
                closed -> {
                    player.removeListener(songs);
                    library.removeListener(songs);
                });
        songs.read();
        dialog.show();
    }

    private static final class Songs extends RecyclerView.Adapter<RecyclerView.ViewHolder>
            implements FairSongRowView.Listener, Player.Listener, FairLibrary.Listener {
        private final Context mContext;
        private final Runnable mClose;
        private List<FairSongRowView.Look> mSongs = new ArrayList<>();

        private Songs(Context context, Runnable close) {
            mContext = context;
            mClose = close;
        }

        private void read() {
            FairPlayer player = FairPlayer.get(mContext);
            FairLibrary library = FairLibrary.get(mContext);
            FairQueue queue = player.queue();
            if (queue == null) {
                mClose.run();
                return;
            }
            List<String> ids = new ArrayList<>();
            ids.add(queue.current());
            ids.addAll(queue.upNext());
            List<FairSongRowView.Look> songs = new ArrayList<>();
            for (String id : ids) {
                FairSong song = library.song(id);
                if (song == null) continue;
                FairSongRowView.Look look = new FairSongRowView.Look(library, song);
                look.mIsOffline = !NetworkChangeNotifier.isOnline();
                look.mIsCurrent = id.equals(queue.current());
                look.mIsPlaying = player.wantsToPlay();
                songs.add(look);
            }
            if (songs.equals(mSongs)) return;
            mSongs = songs;
            notifyDataSetChanged();
        }

        @Override
        public int getItemCount() {
            return mSongs.size();
        }

        @Override
        public RecyclerView.ViewHolder onCreateViewHolder(ViewGroup parent, int type) {
            FairSongRowView row = new FairSongRowView(mContext, this);
            row.setLayoutParams(
                    new RecyclerView.LayoutParams(FairStyle.match(), FairStyle.wrap()));
            return new RecyclerView.ViewHolder(row) {};
        }

        @Override
        public void onBindViewHolder(RecyclerView.ViewHolder holder, int position) {
            ((FairSongRowView) holder.itemView).show(mSongs.get(position));
        }

        @Override
        public void onSongClicked(FairSongRowView row) {
            if (!row.look().isUnplayable()) FairPlayer.get(mContext).playAt(row.song().id);
        }

        @Override
        public void onMoreClicked(FairSongRowView row, View button) {
            FairMenu menu = new FairMenu(mContext);
            FairSongMenu.addTo(menu, mContext, row.song(), null);
            menu.showAt(button);
        }

        @Override
        public void onEvents(Player player, Player.Events events) {
            read();
        }

        @Override
        public void onLibraryChanged() {
            read();
        }
    }

    private FairQueueSheet() {}
}
