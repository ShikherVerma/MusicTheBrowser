/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;

import androidx.media3.common.AudioAttributes;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.datasource.DataSource;
import androidx.media3.datasource.DefaultDataSource;
import androidx.media3.datasource.DefaultHttpDataSource;
import androidx.media3.datasource.ResolvingDataSource;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory;

import org.chromium.base.Log;
import org.chromium.chrome.browser.content.ContentUtils;
import org.chromium.chrome.browser.playlist.PlaylistServiceObserverImpl.PlaylistServiceObserverImplDelegate;
import org.chromium.chrome.browser.preferences.ChromeSharedPreferences;
import org.chromium.chrome.browser.profiles.ProfileManager;
import org.chromium.mojo.bindings.ConnectionErrorHandler;
import org.chromium.mojo.system.MojoException;
import org.chromium.playlist.mojom.PlaylistEvent;
import org.chromium.playlist.mojom.PlaylistItem;
import org.chromium.playlist.mojom.PlaylistService;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;

/**
 * Music Browser: plays the songs of the library. A song without its copy yet plays from the web and
 * goes on from the copy, at the same second, when its stream stops. Every song starts at 0:00;
 * Previous restarts a song after three seconds (Media3's own rule). What plays next is {@link
 * FairQueue}'s; {@link FairPlaybackService} shows it in the notification and on the lock screen.
 * Main thread only.
 */
public final class FairPlayer
        implements Player.Listener, PlaylistServiceObserverImplDelegate, ConnectionErrorHandler {
    private static final String TAG = "FairPlayer";
    private static final String STATE_KEY = "fair.player_state";
    private static final String REPEAT_KEY = "fair.player_repeat";
    private static final long SAVE_EVERY_MS = 5000;

    private static FairPlayer sInstance;

    private final Context mContext;
    private final ExoPlayer mPlayer;
    private final Handler mHandler = new Handler(Looper.getMainLooper());
    private final Random mRandom = new Random();
    private final Runnable mSaveWhilePlaying = this::saveWhilePlaying;
    private final Runnable mSleep = this::sleepNow;

    private PlaylistService mService;
    private PlaylistServiceObserverImpl mObserver;

    /** The library, as last read. */
    private final Map<String, PlaylistItem> mItems = new HashMap<>();

    /** Songs whose copy is being made now. */
    private final Set<String> mCopying = new HashSet<>();

    /** Songs whose page was asked for a working stream since the queue started. */
    private final Set<String> mLookedUp = new HashSet<>();

    private FairQueue mQueue;

    /** The current song, while it can only go on once its copy is there. */
    private String mWaitingForCopy;

    /** The page of the current stream's site; read on the loading thread. */
    private volatile String mReferrer;

    private volatile String mUserAgent;

    public static FairPlayer get(Context context) {
        if (sInstance == null) sInstance = new FairPlayer(context.getApplicationContext());
        return sInstance;
    }

    private FairPlayer(Context context) {
        mContext = context;
        DataSource.Factory web =
                new ResolvingDataSource.Factory(
                        new DefaultHttpDataSource.Factory(),
                        // Ask as the page that played the song does.
                        spec -> spec.withAdditionalHeaders(webHeaders()));
        mPlayer =
                new ExoPlayer.Builder(context)
                        .setMediaSourceFactory(
                                new DefaultMediaSourceFactory(
                                        new DefaultDataSource.Factory(context, web)))
                        // A page and Music never play together: whoever starts takes the sound.
                        .setAudioAttributes(
                                new AudioAttributes.Builder()
                                        .setUsage(C.USAGE_MEDIA)
                                        .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                                        .build(),
                                /* handleAudioFocus= */ true)
                        .setHandleAudioBecomingNoisy(true)
                        .setWakeMode(C.WAKE_MODE_NETWORK)
                        .build();
        mPlayer.setTrackSelectionParameters(
                mPlayer.getTrackSelectionParameters()
                        .buildUpon()
                        .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, true)
                        .build());
        mPlayer.setRepeatMode(
                ChromeSharedPreferences.getInstance().readInt(REPEAT_KEY, Player.REPEAT_MODE_OFF));
        mPlayer.addListener(this);
    }

    private Map<String, String> webHeaders() {
        Map<String, String> headers = new HashMap<>();
        if (mReferrer != null) headers.put("Referer", mReferrer);
        if (mUserAgent != null) headers.put("User-Agent", mUserAgent);
        return headers;
    }

    // ---- For the screens ----

    /** Position, length, state and errors; add a {@link Player.Listener} to follow them. */
    public Player player() {
        return mPlayer;
    }

    /** Null when nothing was opened. */
    public FairQueue queue() {
        return mQueue;
    }

    /** Whether the player holds a song that plays or waits to. */
    public boolean wantsToPlay() {
        return mPlayer.getPlayWhenReady()
                && mPlayer.getPlaybackState() != Player.STATE_ENDED
                && mPlayer.getMediaItemCount() > 0;
    }

    /** Plays {@code songs} as their own queue, from {@code start} or, when null, the first one. */
    public void play(String title, List<String> songs, String start, boolean shuffled) {
        readLibrary(
                () -> {
                    List<String> known = new ArrayList<>(songs);
                    known.retainAll(mItems.keySet());
                    if (known.isEmpty() || (start != null && !known.contains(start))) return;
                    mLookedUp.clear();
                    open(FairQueue.of(title, known, start, shuffled, mRandom), 0);
                    resume();
                });
    }

    public void resume() {
        if (mQueue == null) return;
        try {
            mContext.startService(new Intent(mContext, FairPlaybackService.class));
        } catch (IllegalStateException notInForeground) {
            Log.w(TAG, "No notification while the app is in the background");
        }
        if (mPlayer.getPlaybackState() == Player.STATE_ENDED) mPlayer.seekToDefaultPosition();
        // Pressing Play on a song that couldn't play asks its page again.
        if (mPlayer.getPlayerError() != null) mLookedUp.remove(mQueue.current());
        mPlayer.prepare();
        mPlayer.play();
    }

    /** After a relaunch: the song that was open, where it was, paused and silent. */
    public void restoreLast() {
        String saved = ChromeSharedPreferences.getInstance().readString(STATE_KEY, "");
        if (mQueue != null || saved.isEmpty()) return;
        readLibrary(
                () -> {
                    if (mQueue != null) return;
                    FairQueue.Saved last = FairQueue.restore(saved, mItems.keySet());
                    if (last == null) return;
                    open(last.queue, last.positionMs);
                    // A song without its copy waits for Play before it asks the web.
                    if (hasCopy(currentItem())) mPlayer.prepare();
                });
    }

    public void setShuffled(boolean shuffled) {
        if (mQueue == null) return;
        mQueue.setShuffled(shuffled, mRandom);
        // Around the current song, which plays on.
        int playing = mPlayer.getCurrentMediaItemIndex();
        mPlayer.removeMediaItems(playing + 1, mPlayer.getMediaItemCount());
        mPlayer.removeMediaItems(0, playing);
        List<MediaItem> order = mediaItems(mQueue.order());
        int current = mQueue.index();
        mPlayer.addMediaItems(1, order.subList(current + 1, order.size()));
        mPlayer.addMediaItems(0, order.subList(0, current));
        save();
    }

    /** One of {@link Player}'s repeat modes. */
    public void setRepeatMode(int mode) {
        mPlayer.setRepeatMode(mode);
        ChromeSharedPreferences.getInstance().writeInt(REPEAT_KEY, mode);
    }

    // ---- Sleep timer ----

    public void sleepAfter(long milliseconds) {
        cancelSleep();
        mHandler.postDelayed(mSleep, milliseconds);
    }

    public void sleepAtEndOfSong() {
        cancelSleep();
        mPlayer.setPauseAtEndOfMediaItems(true);
    }

    public void cancelSleep() {
        mHandler.removeCallbacks(mSleep);
        mPlayer.setPauseAtEndOfMediaItems(false);
    }

    private void sleepNow() {
        mPlayer.pause();
    }

    @Override
    public void onPlayWhenReadyChanged(boolean playWhenReady, int reason) {
        if (reason == Player.PLAY_WHEN_READY_CHANGE_REASON_END_OF_MEDIA_ITEM) cancelSleep();
    }

    // ---- Library ----

    private boolean connect() {
        if (mService != null) return true;
        mService =
                PlaylistServiceFactoryAndroid.getInstance()
                        .getPlaylistService(ProfileManager.getLastUsedRegularProfile(), this);
        if (mService == null) return false;
        mUserAgent = ContentUtils.getBrowserUserAgent();
        mObserver = new PlaylistServiceObserverImpl(this);
        mService.addObserver(mObserver);
        return true;
    }

    @Override
    public void onConnectionError(MojoException error) {
        mService = null;
        if (mObserver != null) mObserver.destroy();
        mObserver = null;
    }

    private void readLibrary(Runnable then) {
        if (!connect()) return;
        mService.getAllPlaylistItems(
                items -> {
                    mItems.clear();
                    for (PlaylistItem item : items) mItems.put(item.id, item);
                    then.run();
                });
    }

    private PlaylistItem currentItem() {
        return mQueue == null ? null : mItems.get(mQueue.current());
    }

    /** The song's own file. A saved stream list (m3u8) is none until its parts are joined. */
    private static String copyOf(PlaylistItem item) {
        if (!item.hlsMediaPath.url.isEmpty()) return item.hlsMediaPath.url;
        return item.cached && !item.mediaPath.url.endsWith(".m3u8") ? item.mediaPath.url : "";
    }

    private static boolean hasCopy(PlaylistItem item) {
        return item != null && !copyOf(item).isEmpty();
    }

    private static MediaItem mediaItem(PlaylistItem item) {
        FairTitle name = FairTitle.of(item.name, item.author);
        String cover = item.thumbnailPath.url;
        return new MediaItem.Builder()
                .setMediaId(item.id)
                .setUri(hasCopy(item) ? copyOf(item) : item.mediaSource.url)
                .setMediaMetadata(
                        new MediaMetadata.Builder()
                                .setTitle(name.title)
                                .setArtist(name.artist)
                                .setArtworkUri(cover.isEmpty() ? null : Uri.parse(cover))
                                .setIsPlayable(true)
                                .setIsBrowsable(false)
                                .setMediaType(MediaMetadata.MEDIA_TYPE_MUSIC)
                                .build())
                .build();
    }

    private List<MediaItem> mediaItems(List<String> songs) {
        List<MediaItem> media = new ArrayList<>();
        for (String song : songs) media.add(mediaItem(mItems.get(song)));
        return media;
    }

    private void open(FairQueue queue, long positionMs) {
        mQueue = queue;
        mWaitingForCopy = null;
        mPlayer.setMediaItems(mediaItems(queue.order()), queue.index(), positionMs);
        noteReferrer();
        save();
    }

    private void noteReferrer() {
        PlaylistItem item = currentItem();
        if (item == null) return;
        String page = item.pageRedirected.url.isEmpty() ? item.pageSource.url : item.pageRedirected.url;
        Uri uri = Uri.parse(page);
        mReferrer = "https".equals(uri.getScheme()) ? "https://" + uri.getAuthority() + "/" : null;
    }

    // ---- From the stream to the copy ----

    private boolean isStreaming() {
        MediaItem playing = mPlayer.getCurrentMediaItem();
        return playing != null
                && playing.localConfiguration != null
                && !"file".equals(playing.localConfiguration.uri.getScheme());
    }

    /** Returns false when there is no copy to go on from. */
    private boolean goOnFromCopy() {
        PlaylistItem item = currentItem();
        if (!isStreaming() || !hasCopy(item)) return false;
        mWaitingForCopy = null;
        int index = mPlayer.getCurrentMediaItemIndex();
        long position = mPlayer.getCurrentPosition();
        mPlayer.addMediaItem(index + 1, mediaItem(item));
        mPlayer.seekTo(index + 1, position);
        mPlayer.removeMediaItem(index);
        mPlayer.prepare();
        return true;
    }

    @Override
    public void onPlaybackStateChanged(int state) {
        if (state == Player.STATE_BUFFERING) goOnFromCopy();
    }

    @Override
    public void onPlayerError(PlaybackException error) {
        Log.w(TAG, "Can't play: %s", error.getErrorCodeName());
        if (mQueue == null || goOnFromCopy()) return;
        String song = mQueue.current();
        if (isStreaming() && mCopying.contains(song)) {
            mWaitingForCopy = song;
        } else if (!isStreaming() || !lookUp(song)) {
            skip();
        }
    }

    /** A stream's address runs out, but its page has a new one: once per song. */
    private boolean lookUp(String song) {
        if (mService == null || !mLookedUp.add(song)) return false;
        mWaitingForCopy = song;
        mService.recoverLocalDataForItem(song, true, item -> copyEnded(song, item));
        return true;
    }

    private void copyEnded(String song, PlaylistItem item) {
        if (item != null && song.equals(item.id)) mItems.put(song, item);
        if (!song.equals(mWaitingForCopy) || goOnFromCopy()) return;
        mWaitingForCopy = null;
        skip();
    }

    /** As a music app passes over a song that isn't available. */
    private void skip() {
        if (!mQueue.skipsUnplayable() || !mPlayer.hasNextMediaItem()) {
            mPlayer.pause();
            return;
        }
        mPlayer.seekToNextMediaItem();
        mPlayer.prepare();
    }

    @Override
    public void onMediaFileDownloadProgressed(
            String id, long total, long received, byte percent, String remaining) {
        mCopying.add(id);
    }

    @Override
    public void onItemCached(PlaylistItem item) {
        mCopying.remove(item.id);
        itemChanged(item);
    }

    @Override
    public void onItemUpdated(PlaylistItem item) {
        itemChanged(item);
    }

    private void itemChanged(PlaylistItem item) {
        boolean gotCopy = hasCopy(item) && !hasCopy(mItems.get(item.id));
        mItems.put(item.id, item);
        int index = mQueue == null ? -1 : mQueue.order().indexOf(item.id);
        if (index < 0 || !gotCopy) return;
        if (index != mPlayer.getCurrentMediaItemIndex()) {
            mPlayer.replaceMediaItem(index, mediaItem(item));
        } else if (mPlayer.getPlaybackState() != Player.STATE_READY) {
            // It stands still. A stream that plays goes on until it stops.
            goOnFromCopy();
        }
    }

    @Override
    public void onEvent(int event, String id) {
        if (event != PlaylistEvent.ITEM_ABORTED) return;
        mCopying.remove(id);
        // Our own lookup gives its answer itself.
        if (!id.equals(mWaitingForCopy) || mLookedUp.contains(id)) return;
        if (!lookUp(id)) copyEnded(id, null);
    }

    @Override
    public void onItemLocalDataDeleted(String id) {
        mItems.remove(id);
        mCopying.remove(id);
        int index = mQueue == null ? -1 : mQueue.order().indexOf(id);
        if (index < 0) return;
        if (!mQueue.remove(id)) {
            mQueue = null;
            mPlayer.stop();
            mPlayer.clearMediaItems();
            save();
            return;
        }
        mPlayer.removeMediaItem(index);
    }

    // ---- The queue follows the player ----

    @Override
    public void onMediaItemTransition(MediaItem item, int reason) {
        if (item == null || mQueue == null) return;
        if (!item.mediaId.equals(mQueue.current())) mWaitingForCopy = null;
        mQueue.movedTo(item.mediaId);
        noteReferrer();
        save();
    }

    @Override
    public void onIsPlayingChanged(boolean isPlaying) {
        mHandler.removeCallbacks(mSaveWhilePlaying);
        if (isPlaying) {
            if (mQueue != null) mQueue.played();
            mHandler.postDelayed(mSaveWhilePlaying, SAVE_EVERY_MS);
        } else {
            save();
        }
    }

    private void saveWhilePlaying() {
        save();
        mHandler.postDelayed(mSaveWhilePlaying, SAVE_EVERY_MS);
    }

    private void save() {
        // A song that ended starts at 0:00 again.
        long position =
                mPlayer.getPlaybackState() == Player.STATE_ENDED ? 0 : mPlayer.getCurrentPosition();
        ChromeSharedPreferences.getInstance()
                .writeString(STATE_KEY, mQueue == null ? "" : mQueue.save(position));
    }
}
