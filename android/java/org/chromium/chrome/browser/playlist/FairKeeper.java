/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.net.Uri;

import org.chromium.chrome.browser.playlist.FairKeepGate.Decision;
import org.chromium.chrome.browser.playlist.FairKeepGate.Song;
import org.chromium.chrome.browser.playlist.FairPageStatus.Reason;
import org.chromium.playlist.mojom.PagePlayback;
import org.chromium.playlist.mojom.PagePlaybackEvent;
import org.chromium.playlist.mojom.PlaylistItem;
import org.chromium.url.mojom.Url;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

/**
 * Music Browser: keeps the songs heard on a page. {@link FairKeepGate} decides which; the listener
 * shows what became of them.
 */
final class FairKeeper {
    private static final double MICROSECONDS = 1_000_000;

    interface Listener {
        /** The page plays a song the library has. */
        void onKnownSong(String songId);

        /** The page plays another song than before, and the library doesn't have it. */
        void onNewSong();

        /** Its copy is being made; {@code songId} is null while its file is looked up. */
        void onKeeping(String pageAddress, String songId);

        /** {@code retry} is null when trying again can't help. */
        void onNotKept(
                String pageAddress,
                Reason reason,
                String title,
                boolean isUserStarted,
                Runnable retry);
    }

    private final Context mContext;
    private final FairLibrary mLibrary;
    private final Listener mListener;

    /** Songs on their way into the library. */
    private final List<Song> mBeingKept = new ArrayList<>();

    /** The song of the last "playing" or "played". */
    private Song mHeard;

    FairKeeper(Context context, Listener listener) {
        mContext = context;
        mLibrary = FairLibrary.get(context);
        mListener = listener;
    }

    void onPagePlayback(String pageAddress, PagePlayback playback) {
        String page = playback.songPage.url.isEmpty() ? pageAddress : playback.songPage.url;
        Song heard = new Song(page, playback.mediaSource.url, playback.duration);
        switch (playback.event) {
            case PagePlaybackEvent.PLAYING:
                mLibrary.whenRead(() -> onPlaying(heard, playback.isPageResolved));
                break;
            case PagePlaybackEvent.PLAYED:
                mHeard = heard;
                mLibrary.whenRead(() -> onPlayed(pageAddress, heard, playback));
                break;
            default:
                break;
        }
    }

    private void onPlaying(Song heard, boolean isPageResolved) {
        // A page's own stream has no name yet; the address of its page tells songs apart.
        if (isPageResolved) return;
        Song before = mHeard;
        mHeard = heard;
        Song known = FairKeepGate.find(heard, false, librarySongs());
        // It has to be heard as long as any other song first.
        if (known != null && FairKeepGate.repairs(heard, false, known)) return;
        if (known != null) {
            mListener.onKnownSong(known.id);
        } else if (before != null && !FairKeepGate.isSameSong(heard, false, before)) {
            mListener.onNewSong();
        }
    }

    private void onPlayed(String pageAddress, Song heard, PagePlayback playback) {
        List<Song> library = librarySongs();
        Song known = FairKeepGate.find(heard, playback.isPageResolved, library);
        if (known != null) {
            Runnable then = () -> mListener.onKnownSong(known.id);
            if (isMisnamed(heard, known, playback)) {
                mLibrary.rename(known.id, playback.title, playback.artist, then);
            } else if (playback.isPageResolved || playback.isProtected) {
                then.run();
            } else if (FairKeepGate.repairs(heard, false, known)) {
                mLibrary.repair(known.id, newItem(heard, playback), then);
            } else {
                mLibrary.heardAt(known.id, playback.mediaSource);
                then.run();
            }
            return;
        }
        library.addAll(mBeingKept);
        Decision decision =
                FairKeepGate.decide(
                        heard,
                        playback.isPageResolved,
                        playback.isAudible,
                        playback.isProtected,
                        playback.isEndless,
                        playback.playedSeconds,
                        library);
        if (decision == Decision.KEEP) {
            keep(pageAddress, heard, playback);
        } else if (decision == Decision.CANT_KEEP) {
            Reason reason = playback.isProtected ? Reason.PROTECTED : Reason.UNKNOWN;
            notKept(pageAddress, reason, playback, null);
        }
    }

    private boolean isMisnamed(Song heard, Song known, PagePlayback playback) {
        FairSong kept = mLibrary.song(known.id);
        // Only a player that names its songs by their own page is sure of the name.
        if (kept == null || playback.songPage.url.isEmpty()) return false;
        List<String> others = new ArrayList<>();
        for (FairSong song : mLibrary.songs()) {
            if (!song.id.equals(kept.id)) others.add(song.name);
        }
        return FairKeepGate.isMisnamed(heard, playback.title, known, kept.name, others);
    }

    private List<Song> librarySongs() {
        List<Song> songs = new ArrayList<>();
        for (FairSong song : mLibrary.songs()) {
            songs.add(new Song(song.id, song.page, song.media, song.seconds));
        }
        return songs;
    }

    private void keep(String pageAddress, Song heard, PagePlayback playback) {
        PlaylistItem item = newItem(heard, playback);
        FairSaveCount saves = FairSaveCount.get();
        if (!saves.reserve(item.id, FairUnlock.get(mContext).isUnlocked())) {
            notKept(pageAddress, Reason.LIMIT, playback, null);
            return;
        }
        mBeingKept.add(heard);
        mListener.onKeeping(pageAddress, null);
        mLibrary.add(
                item,
                added -> {
                    // The library knows it now, or it may be tried again when it is next heard.
                    mBeingKept.remove(heard);
                    saves.finish(item.id, added == null ? null : added.id);
                    if (added == null) {
                        notKept(
                                pageAddress,
                                Reason.FAILED,
                                playback,
                                () -> keep(pageAddress, heard, playback));
                    } else {
                        mListener.onKeeping(pageAddress, added.id);
                    }
                });
    }

    private void notKept(
            String pageAddress, Reason reason, PagePlayback playback, Runnable retry) {
        mListener.onNotKept(
                pageAddress, reason, playback.title, playback.isUserStarted, retry);
    }

    private static PlaylistItem newItem(Song heard, PagePlayback playback) {
        PlaylistItem item = new PlaylistItem();
        // As the browser's own ids: they name the song's folder.
        item.id = UUID.randomUUID().toString().replace("-", "").toUpperCase(Locale.ROOT);
        String host = Uri.parse(heard.page).getHost();
        item.name = !playback.title.isEmpty() ? playback.title : host != null ? host : heard.page;
        item.author = playback.artist;
        item.pageSource = url(heard.page);
        item.pageRedirected = playback.frameUrl;
        item.mediaSource = playback.mediaSource;
        item.mediaPath = playback.mediaSource;
        item.hlsMediaPath = url("");
        item.isBlobFromMediaSource = playback.isPageResolved;
        item.thumbnailSource = playback.thumbnail;
        item.thumbnailPath = playback.thumbnail;
        item.duration = String.valueOf(Math.round(playback.duration * MICROSECONDS));
        item.parents = new String[0];
        return item;
    }

    private static Url url(String address) {
        Url url = new Url();
        url.url = address;
        return url;
    }
}
