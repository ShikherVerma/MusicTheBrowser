/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.net.Uri;

import com.brave.playlist.util.ConstantUtils;

import org.chromium.chrome.browser.playlist.FairKeepGate.Decision;
import org.chromium.chrome.browser.playlist.FairKeepGate.Song;
import org.chromium.playlist.mojom.PagePlayback;
import org.chromium.playlist.mojom.PagePlaybackEvent;
import org.chromium.playlist.mojom.PlaylistItem;
import org.chromium.playlist.mojom.PlaylistService;
import org.chromium.url.mojom.Url;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

/** Music Browser: keeps the songs heard on a page. {@link FairKeepGate} decides which. */
public final class FairKeeper {
    private static final double MICROSECONDS = 1_000_000;

    private final Context mContext;
    private final PlaylistService mService;

    /** Songs on their way into the library. */
    private final List<Song> mBeingKept = new ArrayList<>();

    public FairKeeper(Context context, PlaylistService service) {
        mContext = context;
        mService = service;
    }

    public void onPagePlayback(Url pageUrl, PagePlayback playback) {
        if (playback.event != PagePlaybackEvent.PLAYED) return;
        String page = playback.songPage.url.isEmpty() ? pageUrl.url : playback.songPage.url;
        Song heard = new Song(page, playback.mediaSource.url, playback.duration);
        FairSaveCount.get(mContext)
                .whenReady(
                        () ->
                                mService.getAllPlaylistItems(
                                        items -> keepIfNew(heard, playback, items)));
    }

    private void keepIfNew(Song heard, PagePlayback playback, PlaylistItem[] items) {
        List<Song> library = new ArrayList<>(mBeingKept);
        for (PlaylistItem item : items) {
            library.add(new Song(item.pageSource.url, item.mediaSource.url, secondsOf(item)));
        }
        Decision decision =
                FairKeepGate.decide(
                        heard,
                        playback.isPageResolved,
                        playback.isAudible,
                        playback.isProtected,
                        playback.isEndless,
                        playback.playedSeconds,
                        library);
        if (decision != Decision.KEEP) return;

        PlaylistItem item = newItem(heard, playback);
        FairSaveCount saves = FairSaveCount.get(mContext);
        FairUnlock unlock = FairUnlock.get(mContext);
        if (!saves.reserve(item.id, unlock.isUnlocked())) {
            if (unlock.shouldPresentAfterRefusedSave()) FairUnlockSheet.show(mContext);
            return;
        }
        mBeingKept.add(heard);
        mService.addMediaFiles(
                new PlaylistItem[] {item},
                ConstantUtils.DEFAULT_PLAYLIST,
                true,
                added -> {
                    // The library knows it now, or it may be tried again when it is next heard.
                    mBeingKept.remove(heard);
                    saves.finish(Collections.singletonList(item.id), added.length);
                    FairRecentSongs.record(added);
                });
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

    private static double secondsOf(PlaylistItem item) {
        try {
            return Long.parseLong(item.duration) / MICROSECONDS;
        } catch (NumberFormatException unknown) {
            return 0;
        }
    }

    private static Url url(String address) {
        Url url = new Url();
        url.url = address;
        return url;
    }
}
