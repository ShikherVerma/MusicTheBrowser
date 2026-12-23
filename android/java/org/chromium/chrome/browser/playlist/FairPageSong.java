/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.graphics.Rect;

import org.chromium.base.ObserverList;
import org.chromium.content_public.browser.MediaSession;
import org.chromium.content_public.browser.MediaSessionObserver;
import org.chromium.content_public.browser.WebContents;
import org.chromium.media_session.mojom.MediaSession.SuspendType;
import org.chromium.media_session.mojom.MediaSessionAction;
import org.chromium.services.media_session.MediaImage;
import org.chromium.services.media_session.MediaMetadata;

import java.util.Collections;
import java.util.List;
import java.util.Set;

/**
 * Music Browser: the song a web page plays, for the record beside the address and for Music, which
 * shows it and can pause it. Browse says which page; Chromium's media session says what it plays.
 * Main thread only.
 */
final class FairPageSong {
    interface Listener {
        void onPageSongChanged();
    }

    private static final FairPageSong sInstance = new FairPageSong();

    private final ObserverList<Listener> mListeners = new ObserverList<>();

    private WebContents mPage;
    private MediaSessionObserver mObserver;
    private String mPageTitle = "";
    private String mHost = "";
    private MediaMetadata mMetadata;
    private String mCover = "";
    private Set<Integer> mActions = Collections.emptySet();
    private boolean mIsPlaying;

    /** Paused from Music: the song stays there to go on with. */
    private boolean mIsHeld;

    /** The library's song, when the page plays one of them. */
    private FairSong mKept;

    static FairPageSong get() {
        return sInstance;
    }

    void addListener(Listener listener) {
        mListeners.addObserver(listener);
    }

    void removeListener(Listener listener) {
        mListeners.removeObserver(listener);
    }

    /** Null when no page shows. */
    void follow(WebContents page) {
        // A tab that comes back at a start has no session until its page is loaded.
        if (page == mPage && (page == null || mObserver != null)) return;
        if (mObserver != null) mObserver.stopObserving();
        mObserver = null;
        mPage = page;
        mMetadata = null;
        mCover = "";
        mActions = Collections.emptySet();
        mIsPlaying = false;
        mIsHeld = false;
        MediaSession session = page == null ? null : MediaSession.fromWebContents(page);
        if (session != null) mObserver = observe(session);
        changed();
    }

    /** What names the song when the page's media session doesn't. */
    void describePage(String title, String host) {
        if (title.equals(mPageTitle) && host.equals(mHost)) return;
        mPageTitle = title;
        mHost = host;
        changed();
    }

    /** Null when the library doesn't have it. */
    void setKept(FairSong song) {
        if (song == mKept) return;
        mKept = song;
        changed();
    }

    private MediaSessionObserver observe(MediaSession session) {
        return new MediaSessionObserver(session) {
            @Override
            public void mediaSessionStateChanged(boolean isControllable, boolean isSuspended) {
                mIsPlaying = isControllable && !isSuspended;
                if (mIsPlaying || !isControllable) mIsHeld = false;
                changed();
            }

            @Override
            public void mediaSessionMetadataChanged(MediaMetadata metadata) {
                mMetadata = metadata;
                changed();
            }

            @Override
            public void mediaSessionArtworkChanged(List<MediaImage> images) {
                mCover = largest(images);
                changed();
            }

            @Override
            public void mediaSessionActionsChanged(Set<Integer> actions) {
                mActions = actions;
                changed();
            }

            @Override
            public void mediaSessionDestroyed() {
                mPage = null;
                mObserver = null;
                mIsPlaying = false;
                mIsHeld = false;
                changed();
            }
        };
    }

    private static String largest(List<MediaImage> images) {
        String address = "";
        int largest = -1;
        for (MediaImage image : images) {
            int size = 0;
            for (Rect rect : image.getSizes()) size = Math.max(size, rect.width());
            // Without sizes the last one: lists go from small to large.
            if (size >= largest && "https".equals(image.getSrc().getScheme())) {
                largest = size;
                address = image.getSrc().getSpec();
            }
        }
        return address;
    }

    private void changed() {
        for (Listener listener : mListeners) listener.onPageSongChanged();
    }

    // ---- What Browse and Music show ----

    /** Whether the page's song is the one to show: it plays, or Music paused it. */
    boolean isShown() {
        return mObserver != null && (mIsPlaying || mIsHeld);
    }

    boolean isPlaying() {
        return mIsPlaying;
    }

    /** Null when the library doesn't have it. */
    String keptId() {
        return mKept == null ? null : mKept.id;
    }

    String title() {
        if (mKept != null) return mKept.title;
        return named().title;
    }

    /** The artist, or the site when nobody is named. */
    String credit() {
        String artist = mKept != null ? mKept.artist : named().artist;
        return artist == null ? mHost : artist;
    }

    String cover() {
        return mKept != null && !mKept.cover.isEmpty() ? mKept.cover : mCover;
    }

    private FairTitle named() {
        String title = mMetadata == null || mMetadata.getTitle() == null ? "" : mMetadata.getTitle();
        return title.trim().isEmpty()
                ? FairTitle.of(mPageTitle, "")
                : FairTitle.of(title, mMetadata.getArtist());
    }

    void toggle() {
        MediaSession session = mObserver == null ? null : mObserver.getMediaSession();
        if (session == null) return;
        if (mIsPlaying) {
            mIsHeld = true;
            session.suspend(SuspendType.UI);
        } else {
            session.resume(SuspendType.UI);
        }
    }

    boolean hasNext() {
        return mActions.contains(MediaSessionAction.NEXT_TRACK);
    }

    void next() {
        MediaSession session = mObserver == null ? null : mObserver.getMediaSession();
        if (session != null) session.didReceiveAction(MediaSessionAction.NEXT_TRACK);
    }
}
