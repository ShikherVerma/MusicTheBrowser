/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairLibrary.FairPlaylist;

import java.util.Collections;

/** Music Browser: what can be done with a song, in the lists and in the player. */
final class FairSongMenu {
    /** {@code playlist} is the list the song shows in; null for the library or the player. */
    static void addTo(FairMenu menu, Context context, FairSong song, FairPlaylist playlist) {
        FairLibrary library = FairLibrary.get(context);
        menu.item(
                R.string.fair_add_to_playlist,
                () ->
                        FairDialogs.addToPlaylist(
                                context, Collections.singletonList(song.id), () -> {}));
        if (playlist != null) {
            menu.item(
                    R.string.fair_remove_from_playlist,
                    () ->
                            library.removeFromPlaylist(
                                    playlist, Collections.singletonList(song.id)));
        }
        if (song.page.startsWith("http")) {
            menu.item(R.string.fair_player_open_page, () -> openPage(context, song));
            menu.item(R.string.fair_player_share, () -> share(context, song));
        }
        menu.item(
                R.string.delete,
                () ->
                        FairDialogs.deleteSongs(
                                context, Collections.singletonList(song.id), () -> {}));
    }

    private static void openPage(Context context, FairSong song) {
        FairPages.open(context, song.page);
        PlaylistHostActivity.leave(context);
    }

    private static void share(Context context, FairSong song) {
        Intent send = new Intent(Intent.ACTION_SEND);
        send.setType("text/plain");
        send.putExtra(Intent.EXTRA_SUBJECT, song.title);
        send.putExtra(Intent.EXTRA_TEXT, song.page);
        try {
            context.startActivity(Intent.createChooser(send, null));
        } catch (ActivityNotFoundException nothingToShareWith) {
            // The menu stays as it was.
        }
    }

    private FairSongMenu() {}
}
