/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;

import com.brave.playlist.util.ConstantUtils;

import org.chromium.base.Callback;
import org.chromium.base.Log;
import org.chromium.base.ObserverList;
import org.chromium.chrome.browser.playlist.PlaylistServiceObserverImpl.PlaylistServiceObserverImplDelegate;
import org.chromium.chrome.browser.profiles.ProfileManager;
import org.chromium.mojo.bindings.ConnectionErrorHandler;
import org.chromium.mojo.system.MojoException;
import org.chromium.net.NetworkChangeNotifier;
import org.chromium.playlist.mojom.PagePlayback;
import org.chromium.playlist.mojom.Playlist;
import org.chromium.playlist.mojom.PlaylistEvent;
import org.chromium.playlist.mojom.PlaylistItem;
import org.chromium.playlist.mojom.PlaylistService;
import org.chromium.url.mojom.Url;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Music Browser: the songs and playlists of the browser's playlist service, as last read, for every
 * screen and the player. The service stores them; nothing here writes its preferences. Main thread
 * only.
 */
public final class FairLibrary
        implements PlaylistServiceObserverImplDelegate, ConnectionErrorHandler {
    private static final String TAG = "FairLibrary";

    /** Several events come for one change. */
    private static final long READ_DELAY_MS = 150;

    /** What a listener needs, on the main thread. */
    public interface Listener {
        /** Songs, playlists, their order or their states. */
        default void onLibraryChanged() {}

        /** At once, before the library is read again. */
        default void onSongChanged(FairSong song) {}

        default void onSongDeleted(String id) {}

        default void onCopyProgress(String id, int percent) {}

        default void onCopyEnded(String id, boolean kept) {}

        default void onPagePlayback(String pageAddress, PagePlayback playback) {}
    }

    /** A playlist the user made. */
    public static final class FairPlaylist {
        public final String id;
        public final String name;
        public final List<String> songs;

        private FairPlaylist(String id, String name, List<String> songs) {
            this.id = id;
            this.name = name;
            this.songs = Collections.unmodifiableList(songs);
        }
    }

    public enum KeepState {
        KEPT,
        KEEPING,
        NOT_KEPT,
    }

    /** Songs without a copy whose media address was just seen to work. */
    private final Set<String> mHeardAddresses = new HashSet<>();

    private static FairLibrary sInstance;

    private final Handler mHandler = new Handler(Looper.getMainLooper());
    private final ObserverList<Listener> mListeners = new ObserverList<>();
    private final Runnable mRead = this::read;
    private final List<Runnable> mWhenRead = new ArrayList<>();

    private PlaylistService mService;
    private PlaylistServiceObserverImpl mObserver;
    private boolean mIsRead;

    /** In the library's own order: the default list's songs, then those of other playlists only. */
    private Map<String, FairSong> mSongs = new LinkedHashMap<>();

    /** The songs of the list every new song goes to. */
    private List<String> mDefaultList = new ArrayList<>();

    private List<FairPlaylist> mPlaylists = new ArrayList<>();
    private List<String> mNewestFirst = new ArrayList<>();

    /** Copies being made, with the percentage once it is known. */
    private final Map<String, Integer> mKeeping = new HashMap<>();

    /** Songs of 1.0 that were only a list of parts and are kept anew, since the app started. */
    private final Set<String> mKeptAnew = new HashSet<>();

    public static FairLibrary get(Context context) {
        if (sInstance == null) sInstance = new FairLibrary();
        return sInstance;
    }

    private FairLibrary() {}

    public void addListener(Listener listener) {
        mListeners.addObserver(listener);
        connect();
    }

    public void removeListener(Listener listener) {
        mListeners.removeObserver(listener);
    }

    // ---- The library as last read ----

    /** Runs once the library was read; at once when it already is. */
    public void whenRead(Runnable then) {
        if (mIsRead) {
            then.run();
            return;
        }
        mWhenRead.add(then);
        connect();
    }

    public boolean isRead() {
        return mIsRead;
    }

    /** All songs of all playlists. */
    public Collection<FairSong> songs() {
        return Collections.unmodifiableCollection(mSongs.values());
    }

    public Set<String> ids() {
        return Collections.unmodifiableSet(mSongs.keySet());
    }

    /** Null when it isn't in the library. */
    public FairSong song(String id) {
        return mSongs.get(id);
    }

    public List<FairPlaylist> playlists() {
        return Collections.unmodifiableList(mPlaylists);
    }

    /** Null when it is gone. */
    public FairPlaylist playlist(String id) {
        for (FairPlaylist playlist : mPlaylists) {
            if (playlist.id.equals(id)) return playlist;
        }
        return null;
    }

    /** All songs: those with a known order of being kept first, the others in the library's. */
    public List<String> newestFirst() {
        return Collections.unmodifiableList(mNewestFirst);
    }

    public KeepState stateOf(FairSong song) {
        if (song.hasCopy()) return KeepState.KEPT;
        return mKeeping.containsKey(song.id) ? KeepState.KEEPING : KeepState.NOT_KEPT;
    }

    /** 0 while it isn't known. */
    public int percentOf(String id) {
        Integer percent = mKeeping.get(id);
        return percent == null ? 0 : percent;
    }

    // ---- Changes ----

    /** Adds one song; {@code then} gets it, or null when nothing was added. */
    void add(PlaylistItem item, Callback<PlaylistItem> then) {
        if (!connect()) {
            then.onResult(null);
            return;
        }
        mService.addMediaFiles(
                new PlaylistItem[] {item},
                ConstantUtils.DEFAULT_PLAYLIST,
                /* canCache= */ true,
                added -> {
                    if (added.length > 0) {
                        mKeeping.putIfAbsent(added[0].id, 0);
                        FairRecentSongs.record(added[0].id);
                        put(added[0]);
                        readSoon();
                    }
                    then.onResult(added.length > 0 ? added[0] : null);
                });
    }

    /** A page played {@code id} from {@code media}: where its copy, if it has none, comes from. */
    void heardAt(String id, Url media) {
        FairSong song = mSongs.get(id);
        if (song == null || stateOf(song) != KeepState.NOT_KEPT || !connect()) return;
        mHeardAddresses.add(id);
        mService.getPlaylistItem(
                id,
                item -> {
                    if (item == null || item.cached || mService == null) return;
                    item.mediaSource = media;
                    item.mediaPath = media;
                    mService.updateItem(item);
                });
    }

    /** Gives a kept song its own name; one whose copy is still being made waits for the next time. */
    void rename(String id, String name, String author, Runnable then) {
        FairSong song = mSongs.get(id);
        if (song == null || !song.hasCopy() || !connect()) {
            then.run();
            return;
        }
        mService.getPlaylistItem(
                id,
                item -> {
                    if (item != null && mService != null) {
                        item.name = name;
                        item.author = author;
                        mService.updateItem(item);
                        put(item);
                    }
                    then.run();
                });
    }

    /** {@code id} is a web page saved as a song: it becomes {@code heard}, where it stands. */
    void repair(String id, PlaylistItem heard, Runnable then) {
        FairSong song = mSongs.get(id);
        if (song == null || !connect()) return;
        if (song.hasCopy()) mService.removeLocalDataForItem(id);
        mService.getPlaylistItem(
                id,
                item -> {
                    if (item == null || mService == null) return;
                    item.name = heard.name;
                    item.author = heard.author;
                    item.duration = heard.duration;
                    item.pageRedirected = heard.pageRedirected;
                    item.mediaSource = heard.mediaSource;
                    item.mediaPath = heard.mediaPath;
                    if (!heard.thumbnailSource.url.isEmpty()) {
                        item.thumbnailSource = heard.thumbnailSource;
                        item.thumbnailPath = heard.thumbnailPath;
                    }
                    mService.updateItem(item);
                    mHeardAddresses.add(id);
                    put(item);
                    then.run();
                });
    }

    /**
     * Makes the copy of a song that has none, with a fresh address: the one it was just heard at,
     * else from its page. {@code then} runs when that ended, either way.
     */
    public void keepAgain(String id, Runnable then) {
        if (!mSongs.containsKey(id) || !connect()) {
            then.run();
            return;
        }
        copyProgressed(id, 0);
        boolean asksPage = !mHeardAddresses.remove(id);
        // The answer comes after heardAt() has stored its address.
        mService.getPlaylistItem(
                id,
                stored -> {
                    if (mService == null) {
                        then.run();
                        return;
                    }
                    mService.recoverLocalDataForItem(
                            id,
                            /* updateMediaSrcBeforeRecovery= */ asksPage,
                            item -> {
                                if (item != null && id.equals(item.id)) put(item);
                                then.run();
                            });
                });
    }

    /** Its file isn't one: the song stays, as not kept, and is kept when it is next heard. */
    void dropCopy(String id) {
        if (connect()) mService.removeLocalDataForItem(id);
        readSoon();
    }

    /** From the library and every playlist, with its copy. */
    public void delete(Collection<String> ids) {
        if (!connect()) return;
        for (String id : ids) {
            // The service deletes the song with the last list that holds it.
            for (FairPlaylist playlist : mPlaylists) {
                if (playlist.songs.contains(id)) {
                    mService.removeItemFromPlaylist(playlist.id, id);
                }
            }
            if (mDefaultList.contains(id)) {
                mService.removeItemFromPlaylist(ConstantUtils.DEFAULT_PLAYLIST, id);
            }
        }
    }

    /** From one playlist; a song that is in no other list goes back to the library's own. */
    public void removeFromPlaylist(FairPlaylist playlist, Collection<String> ids) {
        if (!connect()) return;
        List<String> only = new ArrayList<>();
        for (String id : ids) if (!isInAnotherList(id, playlist.id)) only.add(id);
        if (!only.isEmpty()) {
            mService.copyItemToPlaylist(
                    only.toArray(new String[0]), ConstantUtils.DEFAULT_PLAYLIST);
        }
        for (String id : ids) mService.removeItemFromPlaylist(playlist.id, id);
        readSoon();
    }

    private boolean isInAnotherList(String id, String playlistId) {
        if (mDefaultList.contains(id)) return true;
        for (FairPlaylist other : mPlaylists) {
            if (!other.id.equals(playlistId) && other.songs.contains(id)) return true;
        }
        return false;
    }

    public void addToPlaylist(String playlistId, Collection<String> ids) {
        if (!connect()) return;
        mService.copyItemToPlaylist(ids.toArray(new String[0]), playlistId);
        readSoon();
    }

    public void createPlaylist(String name, Collection<String> ids) {
        if (!connect()) return;
        Playlist playlist = new Playlist();
        playlist.name = name;
        playlist.items = new PlaylistItem[0];
        mService.createPlaylist(
                playlist,
                created -> {
                    if (created.id != null && !ids.isEmpty()) addToPlaylist(created.id, ids);
                    readSoon();
                });
    }

    public void renamePlaylist(String playlistId, String name) {
        if (!connect()) return;
        mService.renamePlaylist(playlistId, name, renamed -> readSoon());
    }

    /** The playlist goes, its songs stay in the library. */
    public void deletePlaylist(FairPlaylist playlist) {
        if (!connect()) return;
        removeFromPlaylist(playlist, playlist.songs);
        mService.removePlaylist(playlist.id);
    }

    /** Whether the user can put {@code id} at another place of all songs, or of a playlist. */
    public boolean canMove(String playlistId, String id) {
        return playlistId != null || mDefaultList.contains(id);
    }

    /** {@code playlistId} null for all songs, whose order is the default list's. */
    public void move(String playlistId, String id, int to) {
        FairPlaylist playlist = playlistId == null ? null : playlist(playlistId);
        if ((playlistId != null && playlist == null) || !connect()) return;
        int last = (playlist == null ? mDefaultList : playlist.songs).size() - 1;
        mService.reorderItemFromPlaylist(
                playlistId == null ? ConstantUtils.DEFAULT_PLAYLIST : playlistId,
                id,
                (short) Math.max(0, Math.min(to, last)),
                moved -> readSoon());
    }

    // ---- The service ----

    private boolean connect() {
        if (mService != null) return true;
        if (!ProfileManager.isInitialized()) return false;
        mService =
                PlaylistServiceFactoryAndroid.getInstance()
                        .getPlaylistService(ProfileManager.getLastUsedRegularProfile(), this);
        if (mService == null) return false;
        mObserver = new PlaylistServiceObserverImpl(this);
        mService.addObserver(mObserver);
        read();
        return true;
    }

    @Override
    public void onConnectionError(MojoException error) {
        Log.w(TAG, "The playlist service is gone");
        mService = null;
        if (mObserver != null) mObserver.destroy();
        mObserver = null;
        readSoon();
    }

    private void readSoon() {
        mHandler.removeCallbacks(mRead);
        mHandler.postDelayed(mRead, READ_DELAY_MS);
    }

    private void read() {
        mHandler.removeCallbacks(mRead);
        if (mService == null) {
            // Reads once it is connected.
            connect();
            return;
        }
        mService.getAllPlaylists(this::onRead);
    }

    private void onRead(Playlist[] lists) {
        Map<String, Instant> times = FairRecentSongs.readTimes();
        Map<String, FairSong> songs = new LinkedHashMap<>();
        List<FairPlaylist> playlists = new ArrayList<>();
        List<String> defaultList = new ArrayList<>();
        for (Playlist list : lists) {
            if (ConstantUtils.DEFAULT_PLAYLIST.equals(list.id)) {
                for (PlaylistItem item : list.items) {
                    songs.put(item.id, songOf(item, times.get(item.id)));
                    defaultList.add(item.id);
                }
            }
        }
        for (Playlist list : lists) {
            if (ConstantUtils.DEFAULT_PLAYLIST.equals(list.id)) continue;
            List<String> ids = new ArrayList<>();
            for (PlaylistItem item : list.items) {
                if (!songs.containsKey(item.id)) {
                    songs.put(item.id, songOf(item, times.get(item.id)));
                }
                ids.add(item.id);
            }
            playlists.add(new FairPlaylist(list.id, list.name, ids));
        }
        mSongs = songs;
        mPlaylists = playlists;
        mDefaultList = defaultList;

        Set<String> newest = new LinkedHashSet<>(FairRecentSongs.read());
        newest.retainAll(songs.keySet());
        newest.addAll(songs.keySet());
        mNewestFirst = new ArrayList<>(newest);

        int kept = 0;
        for (FairSong song : songs.values()) {
            if (song.hasCopy()) {
                kept++;
                mKeeping.remove(song.id);
            } else if (song.hasOnlyList) {
                keepAnew(song.id);
            }
        }
        mIsRead = true;
        FairSaveCount.get().libraryCounted(kept);

        List<Runnable> waiting = new ArrayList<>(mWhenRead);
        mWhenRead.clear();
        for (Runnable then : waiting) then.run();
        for (Listener listener : mListeners) listener.onLibraryChanged();
    }

    private FairSong songOf(PlaylistItem item, Instant keptAt) {
        return new FairSong.Builder(item.id, item.name, item.author)
                .heardOn(
                        item.pageSource.url,
                        item.pageRedirected.url,
                        item.mediaSource.url,
                        FairSong.secondsOf(item.duration))
                .file(item.cached, item.mediaPath.url, item.hlsMediaPath.url)
                .cover(item.thumbnailPath.url)
                .keptAt(keptAt)
                .build(mSongs.get(item.id));
    }

    private FairSong put(PlaylistItem item) {
        FairSong before = mSongs.get(item.id);
        Instant keptAt =
                before != null ? before.keptAt : FairRecentSongs.readTimes().get(item.id);
        FairSong song = songOf(item, keptAt);
        mSongs.put(song.id, song);
        for (Listener listener : mListeners) listener.onSongChanged(song);
        return song;
    }

    private void keepAnew(String id) {
        if (!NetworkChangeNotifier.isOnline() || !mKeptAnew.add(id)) return;
        mService.removeLocalDataForItem(id);
        copyProgressed(id, 0);
        mService.recoverLocalDataForItem(
                id, /* updateMediaSrcBeforeRecovery= */ true, item -> readSoon());
    }

    private void copyProgressed(String id, int percent) {
        int shown = Math.max(0, Math.min(100, percent));
        mKeeping.put(id, shown);
        for (Listener listener : mListeners) listener.onCopyProgress(id, shown);
    }

    private void copyEnded(String id, boolean kept) {
        mKeeping.remove(id);
        FairSaveCount.get().copyEnded(id, kept);
        for (Listener listener : mListeners) listener.onCopyEnded(id, kept);
        readSoon();
    }

    @Override
    public void onItemCreated(PlaylistItem item) {
        mKeeping.putIfAbsent(item.id, 0);
        readSoon();
    }

    @Override
    public void onMediaFileDownloadProgressed(
            String id, long total, long received, byte percent, String remaining) {
        copyProgressed(id, percent);
    }

    @Override
    public void onItemCached(PlaylistItem item) {
        FairSong song = put(item);
        if (song.hasCopy()) copyEnded(song.id, true);
    }

    @Override
    public void onItemUpdated(PlaylistItem item) {
        put(item);
        readSoon();
    }

    @Override
    public void onEvent(int event, String id) {
        if (event == PlaylistEvent.ITEM_ABORTED) copyEnded(id, false);
        readSoon();
    }

    @Override
    public void onItemLocalDataDeleted(String id) {
        mKeeping.remove(id);
        mSongs.remove(id);
        mNewestFirst.remove(id);
        FairRecentSongs.forget(id);
        FairSaveCount.get().copyEnded(id, false);
        for (Listener listener : mListeners) listener.onSongDeleted(id);
        readSoon();
    }

    @Override
    public void onItemAddedToList(String playlistId, String id) {
        readSoon();
    }

    @Override
    public void onItemRemovedFromList(String playlistId, String id) {
        readSoon();
    }

    @Override
    public void onPlaylistUpdated(Playlist list) {
        readSoon();
    }

    @Override
    public void onPagePlayback(Url pageUrl, PagePlayback playback) {
        for (Listener listener : mListeners) listener.onPagePlayback(pageUrl.url, playback);
    }
}
