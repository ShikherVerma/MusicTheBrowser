/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;

import org.chromium.chrome.R;

import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.List;

/** Music Browser: what plays when a song, a list or a mix is tapped. */
public final class FairMusic {
    /** A row of covers holds this many. */
    static final int LATELY = 12;

    static List<FairSong> lately(FairLibrary library, int most) {
        List<FairSong> songs = new ArrayList<>();
        for (String id : library.newestFirst()) {
            if (songs.size() == most) break;
            songs.add(library.song(id));
        }
        return songs;
    }

    public static void playFromLately(Context context, String id) {
        FairLibrary library = FairLibrary.get(context);
        List<String> songs = new ArrayList<>();
        for (FairSong song : lately(library, LATELY)) songs.add(song.id);
        FairPlayer.get(context)
                .play(context.getString(R.string.fair_music_kept_lately), songs, id, false);
    }

    static void playFromAllSongs(Context context, String id) {
        FairPlayer.get(context)
                .play(
                        context.getString(R.string.fair_music_all_songs),
                        new ArrayList<>(FairLibrary.get(context).ids()),
                        id,
                        false);
    }

    /** "1 song", "212 songs". */
    static String songs(Context context, int count) {
        return count == 1
                ? context.getString(R.string.fair_music_songs_one)
                : context.getString(R.string.fair_music_songs_other, number(count));
    }

    static String number(int count) {
        return NumberFormat.getIntegerInstance().format(count);
    }

    private FairMusic() {}
}
