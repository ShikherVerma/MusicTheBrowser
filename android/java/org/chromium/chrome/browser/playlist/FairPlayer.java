/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;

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

import org.chromium.base.ContextUtils;
import org.chromium.base.Log;
import org.chromium.chrome.browser.content.ContentUtils;
import org.chromium.chrome.browser.playlist.FairLibrary.KeepState;
import org.chromium.chrome.browser.preferences.ChromeSharedPreferences;
import org.chromium.net.NetworkChangeNotifier;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Music Browser: plays the songs of the library. A song without its copy yet plays from the web and
 * goes on from the copy, at the same second, when its stream stops. Every song starts at 0:00;
 * Previous restarts a song after three seconds (Media3's own rule). What plays next is {@link
 * FairQueue}'s; {@link FairPlaybackService} shows it in the notification and on the lock screen.
 * Main thread only.
 */
public final class FairPlayer implements Player.Listener, FairLibrary.Listener {
    private static final String TAG = "FairPlayer";
    private static final String STATE_KEY = "fair.player_state";
    private static final String POSITION_KEY = "fair.player_position";
    private static final String SPEED_KEY = "fair.player_speed";
    private static final String REPEAT_KEY = "fair.player_repeat";
    private static final long SAVE_EVERY_MS = 5000;

    private static FairPlayer sInstance;

    private final Context mContext;
    private final ExoPlayer mPlayer;
    private final Handler mHandler = new Handler(Looper.getMainLooper());
    private final Random mRandom = new Random();
    private final Runnable mSaveWhilePlaying = this::saveWhilePlaying;
    private final Runnable mSleep = this::sleepNow;

    private final FairLibrary mLibrary;

    /** The page of each stream's site, by the stream's address; read on the loading threads. */
    private final Map<String, String> mReferrers = new ConcurrentHashMap<>();

    /** Songs whose page was asked for a working stream since the queue started. */
    private final Set<String> mLookedUp = new HashSet<>();

    private FairQueue mQueue;

    /** The current song, while it can only go on once its copy is there. */
    private String mWaitingForCopy;

    /** The page of the current stream's site; read on the loading thread. */
    private volatile String mReferrer;

    private volatile String mUserAgent;

    /** {@link SystemClock#elapsedRealtime}; 0 without a timer. */
    private long mSleepsAt;

    public static FairPlayer get(Context context) {
        if (sInstance == null) sInstance = new FairPlayer(ContextUtils.getApplicationContext());
        return sInstance;
    }

    /** Whether a song is open, without making the player. */
    static boolean isOpen() {
        return sInstance != null && sInstance.mQueue != null;
    }

    /** Whether a song was open when the app closed. */
    static boolean canRestore() {
        return !ChromeSharedPreferences.getInstance().readString(STATE_KEY, "").isEmpty();
    }

    private FairPlayer(Context context) {
        mContext = context;
        mLibrary = FairLibrary.get(context);
        DataSource.Factory web =
                new ResolvingDataSource.Factory(
                        new DefaultHttpDataSource.Factory(),
                        // Ask as the page that played the song does.
                        spec -> spec.withAdditionalHeaders(webHeaders(spec.uri.toString())));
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
        mPlayer.setPlaybackSpeed(
                ChromeSharedPreferences.getInstance().readFloat(SPEED_KEY, /* defaultValue= */ 1));
        mPlayer.addListener(this);
        mLibrary.addListener(this);
    }

    /** The next song is loaded while this one plays; a stream's parts have addresses of their own. */
    private Map<String, String> webHeaders(String address) {
        Map<String, String> headers = new HashMap<>();
        String referrer = mReferrers.get(address);
        if (referrer == null) referrer = mReferrer;
        if (referrer != null) headers.put("Referer", referrer);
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

    /** The open song; null without one. */
    public FairSong song() {
        return mQueue == null ? null : mLibrary.song(mQueue.current());
    }

    /** Whether the player holds a song that plays or waits to. */
    public boolean wantsToPlay() {
        return mPlayer.getPlayWhenReady()
                && mPlayer.getPlaybackState() != Player.STATE_ENDED
                && mPlayer.getMediaItemCount() > 0;
    }

    /** Plays {@code songs} as their own queue, from {@code start} or, when null, the first one. */
    public void play(String title, List<String> songs, String start, boolean shuffled) {
        mLibrary.whenRead(
                () -> {
                    List<String> known = new ArrayList<>(songs);
                    known.retainAll(mLibrary.ids());
                    if (known.isEmpty() || (start != null && !known.contains(start))) return;
                    mLookedUp.clear();
                    open(FairQueue.of(title, known, start, shuffled, mRandom), 0);
                    resume();
                });
    }

    /** A song of the queue, from 0:00. */
    public void playAt(String song) {
        int index = mQueue == null ? -1 : mQueue.order().indexOf(song);
        if (index < 0) return;
        mPlayer.seekToDefaultPosition(index);
        resume();
    }

    public void togglePlaying() {
        if (wantsToPlay()) {
            mPlayer.pause();
        } else {
            resume();
        }
    }

    public void next() {
        if (mPlayer.hasNextMediaItem()) mPlayer.seekToNextMediaItem();
    }

    /** From 0 to 1; 0 while the length isn't known. */
    public float progress() {
        long length = lengthMs();
        return length <= 0 ? 0 : Math.min(1, (float) mPlayer.getCurrentPosition() / length);
    }

    /** The player's own, or before it has loaded the song the library's; 0 when unknown. */
    public long lengthMs() {
        long length = mPlayer.getDuration();
        if (length != C.TIME_UNSET) return length;
        FairSong song = song();
        return song == null ? 0 : Math.round(song.seconds * 1000);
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
        String position = ChromeSharedPreferences.getInstance().readString(POSITION_KEY, "");
        mLibrary.whenRead(
                () -> {
                    if (mQueue != null) return;
                    FairQueue last = FairQueue.restore(saved, mLibrary.ids());
                    if (last == null) return;
                    open(last, last.restorePosition(position));
                    // A song without its copy waits for Play before it asks the web.
                    if (hasCopy(song())) mPlayer.prepare();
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
        saveQueue();
    }

    /** One of {@link Player}'s repeat modes. */
    public void setRepeatMode(int mode) {
        mPlayer.setRepeatMode(mode);
        ChromeSharedPreferences.getInstance().writeInt(REPEAT_KEY, mode);
    }

    public void setSpeed(float speed) {
        mPlayer.setPlaybackSpeed(speed);
        ChromeSharedPreferences.getInstance().writeFloat(SPEED_KEY, speed);
    }

    // ---- Sleep timer ----

    /** How long until the music stops; 0 without a timer. */
    public long sleepsInMs() {
        return mSleepsAt == 0 ? 0 : Math.max(1, mSleepsAt - SystemClock.elapsedRealtime());
    }

    public boolean sleepsAtEndOfSong() {
        return mPlayer.getPauseAtEndOfMediaItems();
    }

    public void sleepAfter(long milliseconds) {
        cancelSleep();
        mSleepsAt = SystemClock.elapsedRealtime() + milliseconds;
        mHandler.postDelayed(mSleep, milliseconds);
    }

    public void sleepAtEndOfSong() {
        cancelSleep();
        mPlayer.setPauseAtEndOfMediaItems(true);
    }

    public void cancelSleep() {
        mHandler.removeCallbacks(mSleep);
        mSleepsAt = 0;
        mPlayer.setPauseAtEndOfMediaItems(false);
    }

    private void sleepNow() {
        mSleepsAt = 0;
        mPlayer.pause();
    }

    @Override
    public void onPlayWhenReadyChanged(boolean playWhenReady, int reason) {
        if (reason == Player.PLAY_WHEN_READY_CHANGE_REASON_END_OF_MEDIA_ITEM) cancelSleep();
    }

    // ---- Library ----

    private static boolean hasCopy(FairSong song) {
        return song != null && song.hasCopy();
    }

    private MediaItem mediaItem(FairSong song) {
        if (!song.hasCopy()) {
            String referrer = referrerOf(song);
            if (referrer != null) mReferrers.put(song.media, referrer);
        }
        return new MediaItem.Builder()
                .setMediaId(song.id)
                .setUri(song.source())
                .setMediaMetadata(
                        new MediaMetadata.Builder()
                                .setTitle(song.title)
                                .setArtist(song.artist)
                                .setArtworkUri(
                                        song.cover.isEmpty() ? null : Uri.parse(song.cover))
                                .setIsPlayable(true)
                                .setIsBrowsable(false)
                                .setMediaType(MediaMetadata.MEDIA_TYPE_MUSIC)
                                .build())
                .build();
    }

    private List<MediaItem> mediaItems(List<String> songs) {
        List<MediaItem> media = new ArrayList<>();
        for (String song : songs) media.add(mediaItem(mLibrary.song(song)));
        return media;
    }

    private void open(FairQueue queue, long positionMs) {
        mQueue = queue;
        mWaitingForCopy = null;
        mReferrers.clear();
        if (mUserAgent == null) mUserAgent = ContentUtils.getBrowserUserAgent();
        mPlayer.setMediaItems(mediaItems(queue.order()), queue.index(), positionMs);
        mReferrer = referrerOf(song());
        saveQueue();
    }

    private static String referrerOf(FairSong song) {
        if (song == null) return null;
        Uri page = Uri.parse(song.mediaPage);
        return "https".equals(page.getScheme()) ? "https://" + page.getAuthority() + "/" : null;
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
        FairSong song = song();
        if (!isStreaming() || !hasCopy(song)) return false;
        mWaitingForCopy = null;
        int index = mPlayer.getCurrentMediaItemIndex();
        long position = mPlayer.getCurrentPosition();
        mPlayer.addMediaItem(index + 1, mediaItem(song));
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
        FairReviewPrompt.hadProblem();
        String song = mQueue.current();
        if (isStreaming() && isBeingKept(song)) {
            mWaitingForCopy = song;
            return;
        }
        if (!isStreaming()) {
            // On some sites 1.0 saved the web page instead of its song: that is no copy.
            boolean isNoSong =
                    error.errorCode == PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED
                            || error.errorCode
                                    == PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED;
            if (isNoSong) mLibrary.dropCopy(song);
            skip();
        } else if (!lookUp(song)) {
            skip();
        }
    }

    private boolean isBeingKept(String id) {
        FairSong song = mLibrary.song(id);
        return song != null && mLibrary.stateOf(song) == KeepState.KEEPING;
    }

    /** A stream's address runs out, but its page has a new one: once per song. */
    private boolean lookUp(String song) {
        // Without a connection the page would be waited for in vain, song after song.
        if (!NetworkChangeNotifier.isOnline() || !mLookedUp.add(song)) return false;
        mWaitingForCopy = song;
        mLibrary.keepAgain(song, () -> lookUpEnded(song));
        return true;
    }

    private void lookUpEnded(String song) {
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
    public void onSongChanged(FairSong song) {
        int index = mQueue == null ? -1 : mQueue.order().indexOf(song.id);
        if (index < 0) return;
        if (index != mPlayer.getCurrentMediaItemIndex()) {
            mPlayer.replaceMediaItem(index, mediaItem(song));
        } else if (song.hasCopy() && mPlayer.getPlaybackState() != Player.STATE_READY) {
            // It stands still. A stream that plays goes on until it stops.
            goOnFromCopy();
        }
    }

    @Override
    public void onCopyEnded(String id, boolean kept) {
        // Our own lookup gives its answer itself.
        if (kept || !id.equals(mWaitingForCopy) || mLookedUp.contains(id)) return;
        if (!lookUp(id)) lookUpEnded(id);
    }

    /** A song that left the library while nobody could say so. */
    @Override
    public void onLibraryChanged() {
        if (mQueue == null) return;
        for (String id : new ArrayList<>(mQueue.order())) {
            if (mLibrary.song(id) == null) onSongDeleted(id);
        }
    }

    @Override
    public void onSongDeleted(String id) {
        int index = mQueue == null ? -1 : mQueue.order().indexOf(id);
        if (index < 0) return;
        if (!mQueue.remove(id)) {
            mQueue = null;
            mPlayer.stop();
            mPlayer.clearMediaItems();
        } else {
            mPlayer.removeMediaItem(index);
        }
        saveQueue();
    }

    // ---- The queue follows the player ----

    @Override
    public void onMediaItemTransition(MediaItem item, int reason) {
        if (item == null || mQueue == null) return;
        if (!item.mediaId.equals(mQueue.current())) mWaitingForCopy = null;
        mQueue.movedTo(item.mediaId);
        mReferrer = referrerOf(song());
        saveQueue();
    }

    @Override
    public void onIsPlayingChanged(boolean isPlaying) {
        mHandler.removeCallbacks(mSaveWhilePlaying);
        if (isPlaying) {
            if (mQueue != null) mQueue.played();
            mHandler.postDelayed(mSaveWhilePlaying, SAVE_EVERY_MS);
        } else {
            savePosition();
        }
    }

    private void saveWhilePlaying() {
        savePosition();
        mHandler.postDelayed(mSaveWhilePlaying, SAVE_EVERY_MS);
    }

    private void saveQueue() {
        ChromeSharedPreferences.getInstance()
                .writeString(STATE_KEY, mQueue == null ? "" : mQueue.save());
        savePosition();
    }

    private void savePosition() {
        if (mQueue == null) return;
        // A song that ended starts at 0:00 again.
        long position =
                mPlayer.getPlaybackState() == Player.STATE_ENDED ? 0 : mPlayer.getCurrentPosition();
        ChromeSharedPreferences.getInstance()
                .writeString(POSITION_KEY, mQueue.savePosition(position));
    }
}
