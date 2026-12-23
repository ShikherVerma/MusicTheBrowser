/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.text.Editable;
import android.text.InputType;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;
import androidx.media3.common.Player;
import androidx.recyclerview.widget.DiffUtil;
import androidx.recyclerview.widget.ItemTouchHelper;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.LinearSmoothScroller;
import androidx.recyclerview.widget.RecyclerView;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairLibrary.FairPlaylist;
import org.chromium.chrome.browser.playlist.FairLibrary.KeepState;
import org.chromium.chrome.browser.playlist.FairLibraryLayout.Mode;
import org.chromium.chrome.browser.playlist.FairLibraryLayout.Part;
import org.chromium.chrome.browser.playlist.FairMixes.Mix;
import org.chromium.chrome.browser.preferences.ChromeSharedPreferences;
import org.chromium.chrome.browser.settings.SettingsNavigationFactory;
import org.chromium.net.NetworkChangeNotifier;

import java.time.Instant;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Objects;
import java.util.Set;

/**
 * Music Browser: Music: the library, one of its playlists, a search in it, or its songs being
 * edited, and the mini player at the end. {@link #refresh} makes the rows again from the library,
 * the player and what the user is doing; only rows that look different are drawn again.
 */
final class FairLibraryView extends LinearLayout
        implements FairLibrary.Listener,
                FairPageSong.Listener,
                Player.Listener,
                NetworkChangeNotifier.ConnectionTypeObserver {
    interface Host {
        /** Back to Browse. */
        void close();

        void openPlayer();

        /** What Back does may have changed. */
        void onStateChanged();
    }

    /** What of the screen outlives it when its colours or its text size change. */
    static final class State {
        private String mPlaylist;
        private String mQuery;
        private boolean mIsEditing;
        private final Set<String> mSelected = new LinkedHashSet<>();
        private boolean mIsFirstSong;
    }

    private static final String TOLD_FIRST_SONG_KEY = "fair.told_first_song";
    private static final int TOLD_UP_TO = 3;
    private static final int BAR_DP = 52;
    private static final long REFRESH_MS = 100;

    private final Host mHost;
    private final State mState;
    private final FairLibrary mLibrary;
    private final FairPageSong mPage = FairPageSong.get();
    private final Handler mHandler = new Handler(Looper.getMainLooper());
    private final Runnable mRefresh = this::refresh;

    private final LinearLayout mBar;
    private final RecyclerView mList;
    private final LinearLayoutManager mLayout;
    private final Rows mAdapter = new Rows();
    private final ItemTouchHelper mDragging = new ItemTouchHelper(new Drag());
    private final FairMiniPlayerView mMiniPlayer;

    private List<Row> mRows = new ArrayList<>();
    private int mBottomInset;
    private boolean mIsDragged;

    /** In the bar while songs are edited or searched. */
    private TextView mSelectedCount;

    private EditText mSearch;

    FairLibraryView(Context context, State state, Host host) {
        super(context);
        mState = state;
        mHost = host;
        mLibrary = FairLibrary.get(context);
        setOrientation(VERTICAL);

        mBar = FairStyle.row(context);
        mBar.setMinimumHeight(FairStyle.dp(context, BAR_DP));
        int side = FairStyle.dp(context, 4);
        mBar.setPadding(side, 0, side, 0);
        addView(mBar, FairStyle.below(context, 0));

        FrameLayout stage = new FrameLayout(context);
        mList = new RecyclerView(context);
        mLayout = new LinearLayoutManager(context);
        mList.setLayoutManager(mLayout);
        mList.setAdapter(mAdapter);
        mList.setItemAnimator(null);
        mList.setClipToPadding(false);
        mList.setClipChildren(false);
        mDragging.attachToRecyclerView(mList);
        stage.addView(
                mList, new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.match()));
        mMiniPlayer =
                new FairMiniPlayerView(
                        context, /* showsPage= */ true, host::openPlayer, host::close);
        FrameLayout.LayoutParams end =
                new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.wrap());
        end.gravity = Gravity.BOTTOM;
        stage.addView(mMiniPlayer, end);
        addView(stage, new LinearLayout.LayoutParams(FairStyle.match(), 0, 1));

        makeBar();
        refresh();
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        mLibrary.addListener(this);
        mPage.addListener(this);
        FairPlayer.get(getContext()).player().addListener(this);
        NetworkChangeNotifier.addConnectionTypeObserver(this);
        refresh();
    }

    @Override
    protected void onDetachedFromWindow() {
        mHandler.removeCallbacksAndMessages(null);
        mLibrary.removeListener(this);
        mPage.removeListener(this);
        FairPlayer.get(getContext()).player().removeListener(this);
        NetworkChangeNotifier.removeConnectionTypeObserver(this);
        super.onDetachedFromWindow();
    }

    /** The system's bar at the end of the screen, or the keyboard: the list goes on behind it. */
    void setBottomInset(int pixels) {
        if (mBottomInset == pixels) return;
        mBottomInset = pixels;
        placeEnd();
    }

    // ---- Changes ----

    @Override
    public void onLibraryChanged() {
        refreshSoon();
    }

    @Override
    public void onSongChanged(FairSong song) {
        refreshSoon();
    }

    @Override
    public void onSongDeleted(String id) {
        refreshSoon();
    }

    @Override
    public void onCopyProgress(String id, int percent) {
        refreshSoon();
    }

    @Override
    public void onCopyEnded(String id, boolean kept) {
        refreshSoon();
    }

    @Override
    public void onPageSongChanged() {
        refreshSoon();
    }

    @Override
    public void onEvents(Player player, Player.Events events) {
        refreshSoon();
    }

    @Override
    public void onConnectionTypeChanged(int connectionType) {
        refreshSoon();
    }

    /** Several changes come at once, and a copy's progress many times a second. */
    void refreshSoon() {
        if (!mHandler.hasCallbacks(mRefresh)) mHandler.postDelayed(mRefresh, REFRESH_MS);
    }

    // ---- What the user is doing ----

    private Mode mode() {
        if (mState.mIsEditing) return Mode.EDIT;
        if (mState.mQuery != null) return Mode.SEARCH;
        return mState.mPlaylist != null ? Mode.PLAYLIST : Mode.LIBRARY;
    }

    /** Whether Back stays in Music. */
    boolean isNested() {
        return mode() != Mode.LIBRARY;
    }

    void back() {
        if (mState.mIsEditing) {
            mState.mIsEditing = false;
            mState.mSelected.clear();
        } else if (mState.mQuery != null) {
            mState.mQuery = null;
            hideKeyboard();
        } else {
            mState.mPlaylist = null;
        }
        changeMode();
    }

    private void changeMode() {
        makeBar();
        refresh();
        mLayout.scrollToPositionWithOffset(0, 0);
        mHost.onStateChanged();
    }

    private void openPlaylist(FairPlaylist playlist) {
        mState.mPlaylist = playlist.id;
        changeMode();
    }

    private void edit() {
        mState.mIsEditing = true;
        changeMode();
    }

    /** Null in the library. */
    private FairPlaylist playlist() {
        return mState.mPlaylist == null ? null : mLibrary.playlist(mState.mPlaylist);
    }

    /** The songs of the open list, or those a search finds, in their order. */
    private List<FairSong> songs() {
        FairPlaylist playlist = playlist();
        Collection<String> ids = playlist == null ? mLibrary.ids() : playlist.songs;
        String query = mode() == Mode.SEARCH ? mState.mQuery : "";
        List<FairSong> songs = new ArrayList<>();
        for (String id : ids) {
            FairSong song = mLibrary.song(id);
            if (song != null && song.matches(query)) songs.add(song);
        }
        return songs;
    }

    private static List<String> idsOf(List<FairSong> songs) {
        List<String> ids = new ArrayList<>();
        for (FairSong song : songs) ids.add(song.id);
        return ids;
    }

    private String listTitle() {
        FairPlaylist playlist = playlist();
        return playlist == null
                ? getContext().getString(R.string.fair_music_all_songs)
                : playlist.name;
    }

    private void play(String title, List<String> ids, String start, boolean shuffled) {
        FairPlayer.get(getContext()).play(title, ids, start, shuffled);
    }

    // ---- The bar ----

    private void makeBar() {
        Context context = getContext();
        mBar.removeAllViews();
        mSelectedCount = null;
        mSearch = null;
        switch (mode()) {
            case LIBRARY:
                addBack(R.string.fair_mode_browse, mHost::close);
                addButton(R.drawable.fair_ic_search, R.string.fair_search_music, this::search);
                addMore();
                break;
            case PLAYLIST:
                addBack(R.string.fair_mode_music, this::back);
                addMore();
                break;
            case SEARCH:
                addButton(R.drawable.fair_ic_back, R.string.fair_mode_music, this::back);
                addSearchField();
                break;
            case EDIT:
                addButton(R.drawable.fair_ic_close, R.string.fair_common_close, this::back);
                mSelectedCount = FairStyle.oneLine(FairStyle.text(context, 17, R.color.fair_ink));
                FairStyle.capped(mSelectedCount, 17, 1.35f);
                mBar.addView(mSelectedCount, FairStyle.rest());
                addButton(
                        R.drawable.fair_ic_queue,
                        R.string.fair_add_to_playlist,
                        () ->
                                FairDialogs.addToPlaylist(
                                        context, new ArrayList<>(mState.mSelected), this::back));
                addButton(
                        R.drawable.fair_ic_delete,
                        R.string.delete,
                        () ->
                                FairDialogs.deleteSongs(
                                        context, new ArrayList<>(mState.mSelected), this::back));
                break;
        }
    }

    private void addBack(@StringRes int to, Runnable action) {
        Context context = getContext();
        LinearLayout back = FairStyle.row(context);
        back.setMinimumHeight(FairStyle.dp(context, 48));
        back.setPaddingRelative(FairStyle.dp(context, 12), 0, FairStyle.dp(context, 12), 0);
        back.setBackground(FairStyle.ripple(context, null));
        back.addView(
                FairStyle.icon(context, R.drawable.fair_ic_back, R.color.fair_ink),
                FairStyle.square(context, 24));
        TextView words =
                FairStyle.capped(FairStyle.text(context, to, 17, R.color.fair_ink), 17, 1.35f);
        LinearLayout.LayoutParams after =
                new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        after.setMarginStart(FairStyle.dp(context, 12));
        back.addView(words, after);
        FairStyle.asButton(back, words.getText());
        back.setOnClickListener(view -> action.run());
        mBar.addView(back);
        mBar.addView(new View(context), new LinearLayout.LayoutParams(0, 1, 1));
    }

    private ImageButton addButton(
            @DrawableRes int image, @StringRes int label, Runnable action) {
        Context context = getContext();
        ImageButton button = FairStyle.iconButton(context, image, label, R.color.fair_ink);
        int inset = FairStyle.dp(context, 12);
        button.setPadding(inset, inset, inset, inset);
        button.setOnClickListener(view -> action.run());
        mBar.addView(button, FairStyle.square(context, 48));
        return button;
    }

    private void addMore() {
        ImageButton[] more = new ImageButton[1];
        more[0] =
                addButton(
                        R.drawable.fair_ic_more,
                        R.string.fair_music_more,
                        () -> showMenu(more[0]));
    }

    private void showMenu(View button) {
        Context context = getContext();
        FairMenu menu = new FairMenu(context);
        if (!songs().isEmpty()) menu.item(R.string.fair_edit, this::edit);
        FairPlaylist playlist = playlist();
        if (playlist != null) {
            menu.item(
                    R.string.fair_rename_playlist,
                    () -> FairDialogs.renamePlaylist(context, playlist));
            menu.item(
                    R.string.fair_delete_playlist,
                    () -> FairDialogs.deletePlaylist(context, playlist, () -> {}));
        } else {
            menu.item(
                    R.string.fair_new_playlist,
                    () -> FairDialogs.newPlaylist(context, new ArrayList<>(), () -> {}));
            menu.item(
                    R.string.fair_settings_title,
                    () ->
                            SettingsNavigationFactory.createSettingsNavigation()
                                    .startSettings(context));
        }
        menu.showAt(button);
    }

    private void search() {
        if (mLibrary.songs().isEmpty()) return;
        mState.mQuery = "";
        changeMode();
        mSearch.requestFocus();
        InputMethodManager keyboard = keyboard();
        if (keyboard != null) keyboard.showSoftInput(mSearch, 0);
    }

    private void addSearchField() {
        Context context = getContext();
        mSearch = new EditText(context);
        mSearch.setBackground(null);
        mSearch.setSingleLine(true);
        mSearch.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        mSearch.setImeOptions(EditorInfo.IME_ACTION_SEARCH | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
        mSearch.setHint(R.string.fair_search_music);
        mSearch.setTextSize(17);
        FairStyle.capped(mSearch, 17, 1.35f);
        mSearch.setTextColor(context.getColor(R.color.fair_ink));
        mSearch.setHintTextColor(context.getColor(R.color.fair_ink_secondary));
        mSearch.setMinHeight(FairStyle.dp(context, 48));
        mSearch.setText(mState.mQuery);
        mSearch.setSelection(mSearch.length());
        mSearch.setOnEditorActionListener(
                (view, action, event) -> {
                    hideKeyboard();
                    return true;
                });
        mSearch.addTextChangedListener(
                new TextWatcher() {
                    @Override
                    public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

                    @Override
                    public void onTextChanged(CharSequence s, int start, int before, int count) {}

                    @Override
                    public void afterTextChanged(Editable text) {
                        mState.mQuery = text.toString();
                        refresh();
                        mLayout.scrollToPositionWithOffset(0, 0);
                    }
                });
        mBar.addView(mSearch, FairStyle.rest());
    }

    private InputMethodManager keyboard() {
        return getContext().getSystemService(InputMethodManager.class);
    }

    private void hideKeyboard() {
        InputMethodManager keyboard = keyboard();
        if (keyboard != null) keyboard.hideSoftInputFromWindow(getWindowToken(), 0);
    }

    // ---- The rows ----

    private static final class Row {
        private final Part mPart;

        /** The song or the playlist. */
        private final String mId;

        /** What it shows; two equal ones look the same. */
        private final Object mLook;

        private Row(Part part, String id, Object look) {
            mPart = part;
            mId = id;
            mLook = look;
        }
    }

    void refresh() {
        mHandler.removeCallbacks(mRefresh);
        if (mIsDragged) return;
        if (mLibrary.isRead()) {
            if (mState.mPlaylist != null && playlist() == null) {
                mState.mPlaylist = null;
                leaveEditing();
            }
            mState.mSelected.retainAll(mLibrary.ids());
            if (mState.mIsEditing && songs().isEmpty()) leaveEditing();
        }
        showRows(makeRows());
        if (mSelectedCount != null) {
            int count = mState.mSelected.size();
            mSelectedCount.setText(
                    count == 0
                            ? getContext().getString(R.string.fair_edit)
                            : getContext()
                                    .getString(R.string.fair_selected, FairMusic.number(count)));
            for (int i = 2; i < mBar.getChildCount(); i++) enable(mBar.getChildAt(i), count > 0);
        }
        if (mode() == Mode.LIBRARY) {
            enable(mBar.getChildAt(2), !mLibrary.songs().isEmpty());
        }
        placeEnd();
    }

    private void leaveEditing() {
        mState.mIsEditing = false;
        mState.mSelected.clear();
        makeBar();
        mHost.onStateChanged();
    }

    private static void enable(View button, boolean isEnabled) {
        button.setEnabled(isEnabled);
        button.setAlpha(isEnabled ? 1 : 0.3f);
    }

    /** The list ends above the mini player, or above the system's bar when there is none. */
    private void placeEnd() {
        boolean showsPlayer = mMiniPlayer.hasSong() && mode() != Mode.EDIT;
        mMiniPlayer.setVisibility(showsPlayer ? VISIBLE : GONE);
        mMiniPlayer.setTranslationY(-mBottomInset);
        int player =
                showsPlayer ? FairStyle.dp(getContext(), FairMiniPlayerView.HEIGHT_DP) : 0;
        int end = mBottomInset + player + FairStyle.dp(getContext(), 12);
        if (mList.getPaddingBottom() != end) mList.setPadding(0, 0, 0, end);
    }

    private List<Row> makeRows() {
        Context context = getContext();
        List<FairSong> songs = songs();
        boolean isOffline = !NetworkChangeNotifier.isOnline();
        Mode mode = mode();
        List<Mix> mixes = mode == Mode.LIBRARY ? mixes() : new ArrayList<>();
        List<Row> rows = new ArrayList<>();
        for (Part part :
                FairLibraryLayout.parts(
                        mode,
                        mLibrary.isRead(),
                        songs.size(),
                        mixes.size(),
                        mLibrary.playlists().size())) {
            switch (part) {
                case HEADER:
                    rows.add(new Row(part, "", header(songs, isOffline)));
                    break;
                case LATELY:
                    rows.add(
                            new Row(part, "", FairMusic.lately(mLibrary, FairMusic.LATELY)));
                    break;
                case MIXES:
                    rows.add(new Row(part, "", new MixesLook(context, mLibrary, mixes)));
                    break;
                case PLAYLISTS:
                    for (FairPlaylist playlist : mLibrary.playlists()) {
                        rows.add(new Row(part, playlist.id, new PlaylistLook(mLibrary, playlist)));
                    }
                    break;
                case SONGS:
                    addSongs(rows, songs, isOffline);
                    break;
                case EMPTY:
                case PLAYLISTS_HEADING:
                case SONGS_HEADING:
                case NOTHING_FOUND:
                    rows.add(new Row(part, "", ""));
                    break;
            }
        }
        return rows;
    }

    private void addSongs(List<Row> rows, List<FairSong> songs, boolean isOffline) {
        FairPlayer player = FairPlayer.get(getContext());
        boolean isPageShown = mPage.isShown();
        FairSong open = player.song();
        String current = isPageShown ? mPage.keptId() : open == null ? null : open.id;
        boolean isPlaying = isPageShown ? mPage.isPlaying() : player.wantsToPlay();
        for (FairSong song : songs) {
            FairSongRowView.Look look = new FairSongRowView.Look(mLibrary, song);
            look.mIsOffline = isOffline;
            look.mIsCurrent = song.id.equals(current);
            look.mIsPlaying = isPlaying;
            look.mIsEditing = mState.mIsEditing;
            look.mIsSelected = mState.mSelected.contains(song.id);
            look.mCanMove = mLibrary.canMove(mState.mPlaylist, song.id);
            rows.add(new Row(Part.SONGS, song.id, look));
        }
    }

    private List<Mix> mixes() {
        List<FairMixes.Song> newest = new ArrayList<>();
        for (String id : mLibrary.newestFirst()) {
            FairSong song = mLibrary.song(id);
            newest.add(new FairMixes.Song(song.id, song.artist, song.keptAt));
        }
        return FairMixes.from(newest, Instant.now(), ZoneId.systemDefault());
    }

    private FairLibraryHeaderView.Look header(List<FairSong> songs, boolean isOffline) {
        Context context = getContext();
        FairLibraryHeaderView.Look look = new FairLibraryHeaderView.Look();
        FairPlaylist playlist = playlist();
        look.mIsLibrary = playlist == null;
        look.mTitle =
                playlist == null ? context.getString(R.string.fair_mode_music) : playlist.name;
        if (songs.isEmpty()) return look;
        int kept = 0;
        int keeping = 0;
        for (FairSong song : songs) {
            KeepState state = mLibrary.stateOf(song);
            if (state == KeepState.KEPT) kept++;
            if (state == KeepState.KEEPING) keeping++;
        }
        look.mHasPlayButtons = songs.size() > 1;
        look.mIsOffline = isOffline;
        boolean isUnlocked = FairUnlock.get(context).isUnlocked();
        look.mIsNearLimit =
                look.mIsLibrary && !isUnlocked && FairSaveCount.get().isNearLimit();
        look.mSummary = summary(songs.size(), kept, keeping, look.mIsNearLimit);
        if (!look.mIsLibrary) return look;
        look.mIsUnlocked = FairUnlock.get(context).hasUnlockNotice();
        if (kept > 0 && !hasToldFirstSong()) {
            ChromeSharedPreferences.getInstance().writeBoolean(TOLD_FIRST_SONG_KEY, true);
            // A library from before has nothing to learn from it.
            mState.mIsFirstSong = kept <= TOLD_UP_TO;
        }
        look.mIsFirstSong = mState.mIsFirstSong;
        return look;
    }

    private static boolean hasToldFirstSong() {
        return ChromeSharedPreferences.getInstance().readBoolean(TOLD_FIRST_SONG_KEY, false);
    }

    private String summary(int songs, int kept, int keeping, boolean isNearLimit) {
        Context context = getContext();
        StringBuilder summary = new StringBuilder();
        if (kept == songs) {
            summary.append(
                    songs == 1
                            ? context.getString(R.string.fair_music_plays_offline_one)
                            : context.getString(
                                    R.string.fair_music_plays_offline_other,
                                    FairMusic.number(songs)));
        } else {
            summary.append(FairMusic.songs(context, songs));
            if (keeping > 0) {
                summary.append(" · ")
                        .append(
                                context.getString(
                                        R.string.fair_music_still_keeping,
                                        FairMusic.number(keeping)));
            }
            int needInternet = songs - kept - keeping;
            if (needInternet > 0) {
                summary.append(" · ")
                        .append(
                                context.getString(
                                        R.string.fair_music_need_internet,
                                        FairMusic.number(needInternet)));
            }
        }
        if (isNearLimit) {
            FairSaveCount saves = FairSaveCount.get();
            summary.append(" · ")
                    .append(
                            context.getString(
                                    R.string.fair_music_free_left,
                                    FairMusic.number(
                                            Math.max(0, saves.limit() - saves.count()))));
        }
        return summary.toString();
    }

    /** A mix's songs and the covers of the first three. */
    private static final class MixesLook {
        private final List<Mix> mMixes;
        private final List<Object> mParts = new ArrayList<>();

        private MixesLook(Context context, FairLibrary library, List<Mix> mixes) {
            mMixes = mixes;
            for (Mix mix : mixes) {
                mParts.add(FairMixesView.title(context, mix));
                mParts.add(mix.songIds);
                addCovers(mParts, library, mix.songIds, 3);
            }
        }

        @Override
        public boolean equals(Object other) {
            return other instanceof MixesLook && mParts.equals(((MixesLook) other).mParts);
        }

        @Override
        public int hashCode() {
            return mParts.hashCode();
        }
    }

    private static final class PlaylistLook {
        private final FairPlaylist mPlaylist;
        private final List<Object> mParts = new ArrayList<>();

        private PlaylistLook(FairLibrary library, FairPlaylist playlist) {
            mPlaylist = playlist;
            mParts.add(playlist.name);
            mParts.add(playlist.songs.size());
            addCovers(mParts, library, playlist.songs, 4);
        }

        @Override
        public boolean equals(Object other) {
            return other instanceof PlaylistLook && mParts.equals(((PlaylistLook) other).mParts);
        }

        @Override
        public int hashCode() {
            return mParts.hashCode();
        }
    }

    private static void addCovers(
            List<Object> parts, FairLibrary library, List<String> songs, int most) {
        for (int i = 0; i < Math.min(most, songs.size()); i++) {
            FairSong song = library.song(songs.get(i));
            if (song == null) continue;
            parts.add(song.title);
            parts.add(song.cover);
        }
    }

    private void showRows(List<Row> rows) {
        List<Row> before = mRows;
        mRows = rows;
        DiffUtil.calculateDiff(
                        new DiffUtil.Callback() {
                            @Override
                            public int getOldListSize() {
                                return before.size();
                            }

                            @Override
                            public int getNewListSize() {
                                return rows.size();
                            }

                            @Override
                            public boolean areItemsTheSame(int oldIndex, int newIndex) {
                                Row a = before.get(oldIndex);
                                Row b = rows.get(newIndex);
                                return a.mPart == b.mPart && a.mId.equals(b.mId);
                            }

                            @Override
                            public boolean areContentsTheSame(int oldIndex, int newIndex) {
                                return Objects.equals(
                                        before.get(oldIndex).mLook, rows.get(newIndex).mLook);
                            }

                            @Override
                            public Object getChangePayload(int oldIndex, int newIndex) {
                                // The same view shows it, without a flash.
                                return true;
                            }
                        })
                .dispatchUpdatesTo(mAdapter);
    }

    private static final class Holder extends RecyclerView.ViewHolder {
        private Holder(View view) {
            super(view);
        }
    }

    private static final List<Part> PARTS = Arrays.asList(Part.values());

    private final class Rows extends RecyclerView.Adapter<Holder> {
        @Override
        public int getItemCount() {
            return mRows.size();
        }

        @Override
        public int getItemViewType(int position) {
            return PARTS.indexOf(mRows.get(position).mPart);
        }

        @Override
        public Holder onCreateViewHolder(ViewGroup parent, int type) {
            View view = createView(PARTS.get(type));
            view.setLayoutParams(
                    new RecyclerView.LayoutParams(FairStyle.match(), FairStyle.wrap()));
            return new Holder(view);
        }

        @Override
        public void onBindViewHolder(Holder holder, int position) {
            bind(holder.itemView, mRows.get(position));
        }
    }

    private View createView(Part part) {
        Context context = getContext();
        switch (part) {
            case HEADER:
                return new FairLibraryHeaderView(context, new HeaderListener());
            case EMPTY:
                return new FairLibraryEmptyView(
                        context,
                        () -> {
                            FairPages.focusAddress();
                            mHost.close();
                        },
                        () -> {
                            FairPages.playSample(context);
                            mHost.close();
                        });
            case LATELY:
                return new FairShelfView(
                        context,
                        this::scrollToSongs,
                        song -> FairMusic.playFromLately(context, song.id));
            case MIXES:
                return new FairMixesView(
                        context,
                        mix ->
                                play(
                                        FairMixesView.title(context, mix),
                                        mix.songIds,
                                        null,
                                        /* shuffled= */ false));
            case PLAYLISTS:
                return new FairPlaylistRowView(context);
            case SONGS:
                return new FairSongRowView(context, new SongListener());
            case PLAYLISTS_HEADING:
                return heading(R.string.fair_music_playlists);
            case SONGS_HEADING:
                return heading(R.string.fair_music_all_songs);
            case NOTHING_FOUND:
            default:
                TextView nothing =
                        FairStyle.text(
                                context, R.string.fair_search_nothing, 16, R.color.fair_ink_secondary);
                int side = FairStyle.dp(context, 20);
                nothing.setPadding(side, side, side, side);
                return nothing;
        }
    }

    private View heading(@StringRes int words) {
        TextView heading = FairStyle.heading(getContext(), words, 23);
        int side = FairStyle.dp(getContext(), 20);
        heading.setPadding(
                side, FairStyle.dp(getContext(), 26), side, FairStyle.dp(getContext(), 4));
        return heading;
    }

    @SuppressWarnings("unchecked")
    private void bind(View view, Row row) {
        switch (row.mPart) {
            case HEADER:
                ((FairLibraryHeaderView) view).show((FairLibraryHeaderView.Look) row.mLook);
                break;
            case LATELY:
                ((FairShelfView) view).show((List<FairSong>) row.mLook);
                break;
            case MIXES:
                ((FairMixesView) view).show(((MixesLook) row.mLook).mMixes);
                break;
            case PLAYLISTS:
                FairPlaylist playlist = ((PlaylistLook) row.mLook).mPlaylist;
                ((FairPlaylistRowView) view).show(playlist);
                view.setOnClickListener(clicked -> openPlaylist(playlist));
                break;
            case SONGS:
                ((FairSongRowView) view).show((FairSongRowView.Look) row.mLook);
                break;
            case EMPTY:
            case PLAYLISTS_HEADING:
            case SONGS_HEADING:
            case NOTHING_FOUND:
                break;
        }
    }

    private void scrollToSongs() {
        for (int i = 0; i < mRows.size(); i++) {
            if (mRows.get(i).mPart != Part.SONGS_HEADING) continue;
            LinearSmoothScroller scroller =
                    new LinearSmoothScroller(getContext()) {
                        @Override
                        protected int getVerticalSnapPreference() {
                            return SNAP_TO_START;
                        }
                    };
            scroller.setTargetPosition(i);
            mLayout.startSmoothScroll(scroller);
            return;
        }
    }

    private final class HeaderListener implements FairLibraryHeaderView.Listener {
        @Override
        public void onPlayAll(boolean shuffled) {
            play(listTitle(), idsOf(songs()), null, shuffled);
        }

        @Override
        public void onUnlockClicked() {
            FairUnlockSheet.show(getContext());
        }

        @Override
        public void onFirstSongClosed() {
            mState.mIsFirstSong = false;
            refresh();
        }

        @Override
        public void onUnlockedClosed() {
            FairUnlock.get(getContext()).clearUnlockNotice();
            refresh();
        }
    }

    private final class SongListener implements FairSongRowView.Listener {
        @Override
        public void onSongClicked(FairSongRowView row) {
            FairSong song = row.song();
            if (mState.mIsEditing) {
                if (!mState.mSelected.remove(song.id)) mState.mSelected.add(song.id);
                refresh();
            } else if (row.look().mState == KeepState.NOT_KEPT && !row.look().mIsOffline) {
                mLibrary.keepAgain(song.id, () -> {});
            } else if (!row.look().isUnplayable()) {
                hideKeyboard();
                if (mode() == Mode.SEARCH) {
                    // The song found, and after it the rest of the library.
                    FairMusic.playFromAllSongs(getContext(), song.id);
                } else {
                    play(listTitle(), idsOf(songs()), song.id, /* shuffled= */ false);
                }
            }
        }

        @Override
        public void onMoreClicked(FairSongRowView row, View button) {
            FairMenu menu = new FairMenu(getContext());
            FairSongMenu.addTo(menu, getContext(), row.song(), playlist());
            menu.showAt(button);
        }

        @Override
        public void onDragStarted(FairSongRowView row) {
            RecyclerView.ViewHolder holder = mList.findContainingViewHolder(row);
            if (holder != null) mDragging.startDrag(holder);
        }

        @Override
        public void onMoveBy(FairSongRowView row, int places) {
            int from = idsOf(songs()).indexOf(row.song().id);
            if (from < 0) return;
            mLibrary.move(mState.mPlaylist, row.song().id, from + places);
        }
    }

    // ---- Dragging a song to its place ----

    private final class Drag extends ItemTouchHelper.Callback {
        @Override
        public boolean isLongPressDragEnabled() {
            return false;
        }

        @Override
        public int getMovementFlags(RecyclerView list, RecyclerView.ViewHolder holder) {
            return makeMovementFlags(
                    mState.mIsEditing ? ItemTouchHelper.UP | ItemTouchHelper.DOWN : 0, 0);
        }

        @Override
        public void onSelectedChanged(RecyclerView.ViewHolder holder, int action) {
            super.onSelectedChanged(holder, action);
            if (action == ItemTouchHelper.ACTION_STATE_DRAG) mIsDragged = true;
        }

        @Override
        public boolean onMove(
                RecyclerView list, RecyclerView.ViewHolder from, RecyclerView.ViewHolder to) {
            int start = from.getBindingAdapterPosition();
            int end = to.getBindingAdapterPosition();
            if (start < 0 || end < 0) return false;
            // Songs of other playlists only have no place of their own among all songs.
            if (!((FairSongRowView.Look) mRows.get(end).mLook).mCanMove) return false;
            mRows.add(end, mRows.remove(start));
            mAdapter.notifyItemMoved(start, end);
            return true;
        }

        @Override
        public void onSwiped(RecyclerView.ViewHolder holder, int direction) {}

        @Override
        public void clearView(RecyclerView list, RecyclerView.ViewHolder holder) {
            super.clearView(list, holder);
            if (!mIsDragged) return;
            mIsDragged = false;
            int place = holder.getBindingAdapterPosition();
            if (place >= 0) mLibrary.move(mState.mPlaylist, mRows.get(place).mId, place);
        }
    }
}
