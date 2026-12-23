/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;
import android.content.Context;
import android.graphics.Color;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.ColorRes;
import androidx.annotation.StringRes;
import androidx.coordinatorlayout.widget.CoordinatorLayout;
import androidx.media3.common.Player;

import org.chromium.base.ActivityState;
import org.chromium.base.ApplicationStatus;
import org.chromium.base.Callback;
import org.chromium.base.supplier.NonNullObservableSupplier;
import org.chromium.base.supplier.NullableObservableSupplier;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.app.BraveActivity;
import org.chromium.chrome.browser.browser_controls.BottomControlsLayer;
import org.chromium.chrome.browser.browser_controls.BottomControlsStacker;
import org.chromium.chrome.browser.browser_controls.BottomControlsStacker.LayerScrollBehavior;
import org.chromium.chrome.browser.browser_controls.BottomControlsStacker.LayerType;
import org.chromium.chrome.browser.browser_controls.BottomControlsStacker.LayerVisibility;
import org.chromium.chrome.browser.browser_controls.BrowserControlsStateProvider.ControlsPosition;
import org.chromium.chrome.browser.browser_controls.BrowserControlsStateProvider;
import org.chromium.chrome.browser.fullscreen.FullscreenManager;
import org.chromium.chrome.browser.playlist.FairPageStatus.Reason;
import org.chromium.chrome.browser.playlist.FairPageStatus.Sign;
import org.chromium.chrome.browser.preferences.ChromeSharedPreferences;
import org.chromium.chrome.browser.tab.CurrentTabObserver;
import org.chromium.chrome.browser.tab.Tab;
import org.chromium.chrome.browser.tab.TabObserver;
import org.chromium.playlist.mojom.PagePlayback;
import org.chromium.playlist.mojom.PagePlaybackEvent;
import org.chromium.ui.KeyboardVisibilityDelegate;
import org.chromium.url.GURL;

import java.util.List;

/**
 * Music Browser: what Browse shows of the page's song and of Music: the sign in the address field,
 * the record, the ticket and the mini player above the address. The iPhone app's
 * FairBrowseController. What shows is decided from the song, the page and the state of the bars, in
 * {@link #update}, never from a size.
 */
public final class FairBrowseController
        implements FairLibrary.Listener,
                FairKeeper.Listener,
                FairPageSong.Listener,
                Player.Listener,
                BottomControlsLayer,
                BrowserControlsStateProvider.Observer,
                KeyboardVisibilityDelegate.KeyboardVisibilityListener {
    private static final String TOLD_KEPT_KEY = "fair.told_first_kept";
    private static final String NEW_SONGS_KEY = "fair.new_songs";

    /** A page that goes on to its next song is still playing after this. */
    private static final long REVIEW_DELAY_MS = 4000;

    private final Activity mActivity;
    private final FairRecordButton mRecord;
    private final Callback<Sign> mShowSign;
    private final BottomControlsStacker mStacker;
    private final BrowserControlsStateProvider mControls;
    private final FullscreenManager mFullscreen;
    private final KeyboardVisibilityDelegate mKeyboard;
    private final NonNullObservableSupplier<Boolean> mAddressFocus;
    private final Callback<Boolean> mOnFocusOrFullscreen = value -> updateSoon();
    private final CurrentTabObserver mTabObserver;
    private final Handler mHandler = new Handler(Looper.getMainLooper());
    private final Runnable mUpdate = this::update;

    private final FairLibrary mLibrary;
    private final FairKeeper mKeeper;
    private final FairPageSong mPageSong = FairPageSong.get();
    private final FairPageStatus mStatus = new FairPageStatus();

    /** Above the bars: ticket, hint, mini player. */
    private final LinearLayout mDock;

    private final FairTicketView mTicket;
    private final View mHint;

    /** Made with the player, once there is a song in it. */
    private FairMiniPlayerView mMiniPlayer;

    private Tab mTab;
    private boolean mIsHintClosed;
    private boolean mIsMiniPlayerShown;

    /** Kept songs the tag counts once the ticket that says so has gone. */
    private int mWaitingForTag;

    /** For "Try again" on the page it happened on. */
    private Runnable mRetry;

    private String mNotKeptTitle = "";

    public FairBrowseController(
            Activity activity,
            FairRecordButton record,
            Callback<Sign> showSign,
            BottomControlsStacker stacker,
            BrowserControlsStateProvider controls,
            FullscreenManager fullscreen,
            KeyboardVisibilityDelegate keyboard,
            NonNullObservableSupplier<Boolean> addressFocus,
            NullableObservableSupplier<Tab> tabs) {
        mActivity = activity;
        mRecord = record;
        mShowSign = showSign;
        mStacker = stacker;
        mControls = controls;
        mFullscreen = fullscreen;
        mKeyboard = keyboard;
        mAddressFocus = addressFocus;
        mLibrary = FairLibrary.get(activity);
        mKeeper = new FairKeeper(activity, this);

        mDock = FairStyle.column(activity);
        mDock.setClipChildren(false);
        mDock.setClipToPadding(false);
        mTicket = new FairTicketView(activity, this::onTicketHidden);
        mHint = createHint(activity);
        mDock.addView(mTicket, FairStyle.below(activity, 0));
        mDock.addView(mHint, FairStyle.below(activity, 0));
        ViewGroup browse = activity.findViewById(R.id.coordinator);
        CoordinatorLayout.LayoutParams dock =
                new CoordinatorLayout.LayoutParams(FairStyle.match(), FairStyle.wrap());
        dock.gravity = Gravity.BOTTOM;
        browse.addView(mDock, dock);

        mRecord.setOnClickListener(view -> openMusic());
        mStacker.addLayer(this);
        mControls.addObserver(this);
        mKeyboard.addKeyboardVisibilityListener(this);
        mAddressFocus.addSyncObserver(mOnFocusOrFullscreen);
        mFullscreen.getPersistentFullscreenModeSupplier().addSyncObserver(mOnFocusOrFullscreen);
        mPageSong.addListener(this);
        mLibrary.addListener(this);
        FairUnlock.get(activity);
        mTabObserver = new CurrentTabObserver(tabs, new PageObserver(), this::onTabShown);
        mTabObserver.triggerWithCurrentTab();
        if (FairPlayer.canRestore()) player().restoreLast();
        mLibrary.whenRead(
                () -> {
                    // A library from before has nothing left to learn about keeping.
                    if (!mLibrary.songs().isEmpty()) setToldFirstKept();
                });
        updateSoon();
    }

    public void destroy() {
        mHandler.removeCallbacksAndMessages(null);
        mTabObserver.destroy();
        mLibrary.removeListener(this);
        mPageSong.removeListener(this);
        mPageSong.follow(null);
        if (mMiniPlayer != null) player().player().removeListener(this);
        mFullscreen.getPersistentFullscreenModeSupplier().removeObserver(mOnFocusOrFullscreen);
        mAddressFocus.removeObserver(mOnFocusOrFullscreen);
        mKeyboard.removeKeyboardVisibilityListener(this);
        mControls.removeObserver(this);
        mStacker.removeLayer(this);
    }

    private FairPlayer player() {
        FairPlayer player = FairPlayer.get(mActivity);
        if (mMiniPlayer == null) {
            mMiniPlayer =
                    new FairMiniPlayerView(
                            mActivity,
                            /* showsPage= */ false,
                            () -> PlaylistHostActivity.openPlayer(mActivity),
                            /* openPage= */ null);
            mMiniPlayer.setVisibility(View.GONE);
            mDock.addView(mMiniPlayer, FairStyle.below(mActivity, 0));
            player.player().addListener(this);
        }
        return player;
    }

    // ---- The page ----

    private final class PageObserver implements TabObserver {
        @Override
        public void onUrlUpdated(Tab tab) {
            onAddress(tab);
        }

        @Override
        public void onTitleUpdated(Tab tab) {
            describePage(tab);
        }

        @Override
        public void onContentChanged(Tab tab) {
            mPageSong.follow(tab.getWebContents());
        }

        @Override
        public void onBackgroundColorChanged(Tab tab, int color) {
            if (mActivity instanceof BraveActivity) {
                ((BraveActivity) mActivity).updateFairStatusBar();
            }
        }

        @Override
        public void onPageLoadFinished(Tab tab, GURL address) {
            mPageSong.follow(tab.getWebContents());
            FairPages.onPageLoaded(tab);
        }
    }

    private void onTabShown(Tab tab) {
        mTab = tab;
        mPageSong.follow(tab == null ? null : tab.getWebContents());
        if (tab != null) onAddress(tab);
        updateSoon();
    }

    private void onAddress(Tab tab) {
        mPageSong.follow(tab.getWebContents());
        mStatus.showsPage(tab.getUrl().getSpec());
        describePage(tab);
        updateSoon();
    }

    private void describePage(Tab tab) {
        mPageSong.describePage(tab.getTitle(), tab.getUrl().getHost());
    }

    /**
     * What the system's bar over a page shows: the site's own colour, else the page's. 0 where that
     * isn't a page: Home, typing, or a bar of ours on top.
     */
    public int colorAbovePage(Tab tab) {
        if (tab.isNativePage()
                || mAddressFocus.get()
                || mControls.getControlsPosition() == ControlsPosition.TOP) {
            return 0;
        }
        int color = tab.getThemeColor();
        if (Color.alpha(color) == 0) color = tab.getBackgroundColor();
        return Color.alpha(color) == 0 ? 0 : color | 0xff000000;
    }

    @Override
    public void onPagePlayback(String pageAddress, PagePlayback playback) {
        if (mTab != null) mPageSong.follow(mTab.getWebContents());
        mKeeper.onPagePlayback(pageAddress, playback);
        if (playback.event == PagePlaybackEvent.ENDED && mStatus.sign() == Sign.KEPT) {
            mHandler.postDelayed(this::askForReview, REVIEW_DELAY_MS);
        }
    }

    private void askForReview() {
        if (mPageSong.isPlaying() || isMusicPlaying() || !isInFront()) return;
        FairReviewPrompt.afterSong(mActivity, mAddressFocus.get() || isFullscreen());
    }

    // ---- What became of a song ----

    @Override
    public void onKnownSong(String songId) {
        FairSong song = mLibrary.song(songId);
        if (song == null) return;
        switch (mLibrary.stateOf(song)) {
            case KEPT:
                mStatus.kept(songId);
                break;
            case KEEPING:
                mStatus.keeping(songId);
                break;
            case NOT_KEPT:
                // It is in the library and was heard again: a chance to make its copy.
                mStatus.keeping(songId);
                mLibrary.keepAgain(songId, () -> {});
                break;
        }
        updateSoon();
    }

    @Override
    public void onNewSong() {
        mStatus.clear();
        updateSoon();
    }

    @Override
    public void onKeeping(String pageAddress, String songId) {
        if (mStatus.isOn(pageAddress)) mStatus.keeping(songId);
        updateSoon();
    }

    @Override
    public void onNotKept(
            String pageAddress,
            Reason reason,
            String title,
            boolean isUserStarted,
            Runnable retry) {
        if (!isUserStarted && reason != Reason.FAILED) return;
        if (reason != Reason.LIMIT) FairReviewPrompt.hadProblem();
        if (!mStatus.isOn(pageAddress)) {
            // The user has moved on; the song is told about without a sign.
            if (retry != null && isInFront()) tellFailed(title, retry);
            return;
        }
        mRetry = retry;
        mNotKeptTitle = title;
        // Asked for before anything is shown: the sheet has its own rule for how often it comes.
        boolean showsSheet =
                reason == Reason.LIMIT
                        && isInFront()
                        && FairUnlock.get(mActivity).shouldPresentAfterRefusedSave();
        boolean isNews = mStatus.notKept(reason, null);
        if (showsSheet) {
            FairUnlockSheet.show(mActivity, title);
        } else if (isNews && isInFront()) {
            explain();
        }
        updateSoon();
    }

    @Override
    public void onCopyEnded(String id, boolean kept) {
        boolean isThePages = id.equals(mStatus.songId());
        FairSong song = mLibrary.song(id);
        if (kept) {
            mStatus.copyEnded(id, true);
            if (song != null) onSongKept(song);
        } else if (isThePages) {
            FairReviewPrompt.hadProblem();
            mRetry = () -> keepAgain(id);
            mNotKeptTitle = song == null ? "" : song.title;
            if (mStatus.notKept(Reason.FAILED, id) && isInFront()) explain();
        }
        updateSoon();
    }

    private void keepAgain(String id) {
        mStatus.keeping(id);
        mLibrary.keepAgain(id, () -> {});
        updateSoon();
    }

    /** The first song is told with a ticket; later ones only with the tag on the record. */
    private void onSongKept(FairSong song) {
        mWaitingForTag++;
        if (isInFront() && !hasToldFirstKept()) {
            setToldFirstKept();
            mTicket.showKept(song);
        } else if (mTicket.getVisibility() != View.VISIBLE) {
            countNewSongs();
        }
    }

    private void onTicketHidden() {
        countNewSongs();
        updateSoon();
    }

    private void countNewSongs() {
        if (mWaitingForTag == 0) return;
        int count = newSongs() + mWaitingForTag;
        mWaitingForTag = 0;
        ChromeSharedPreferences.getInstance().writeInt(NEW_SONGS_KEY, count);
        updateSoon();
    }

    private static int newSongs() {
        return ChromeSharedPreferences.getInstance().readInt(NEW_SONGS_KEY, 0);
    }

    /** Music is open: every song in it has been seen. */
    static void clearNewSongs() {
        if (newSongs() > 0) ChromeSharedPreferences.getInstance().writeInt(NEW_SONGS_KEY, 0);
    }

    private static boolean hasToldFirstKept() {
        return ChromeSharedPreferences.getInstance().readBoolean(TOLD_KEPT_KEY, false);
    }

    private static void setToldFirstKept() {
        ChromeSharedPreferences.getInstance().writeBoolean(TOLD_KEPT_KEY, true);
    }

    /** Why the page's song isn't kept. */
    private void explain() {
        Reason reason = mStatus.reason();
        if (reason == null) return;
        switch (reason) {
            case PROTECTED:
                tell(R.string.fair_toast_drm, R.color.fair_ink, R.string.fair_toast_drm_sub);
                break;
            case UNKNOWN:
                tell(
                        R.string.fair_toast_not_kept,
                        R.color.fair_ink,
                        R.string.fair_toast_not_kept_sub);
                break;
            case LIMIT:
                String title = mNotKeptTitle;
                mTicket.showMessage(
                        title,
                        R.string.fair_toast_limit,
                        R.color.fair_system_warning,
                        R.string.fair_toast_limit_sub,
                        R.string.fair_toast_unlock,
                        () -> FairUnlockSheet.show(mActivity, title));
                break;
            case FAILED:
                tellFailed(mNotKeptTitle, mRetry);
                break;
        }
    }

    private void tellFailed(String title, Runnable retry) {
        mTicket.showMessage(
                title,
                R.string.fair_toast_failed,
                R.color.fair_system_error,
                R.string.fair_toast_failed_sub,
                R.string.fair_toast_retry,
                retry);
    }

    private void tell(@StringRes int message, @ColorRes int colour, @StringRes int detail) {
        mTicket.showMessage(mNotKeptTitle, message, colour, detail, 0, null);
    }

    /** A tap on the sign in the address field. */
    public void onSignClicked() {
        switch (mStatus.sign()) {
            case KEEPING:
            case KEPT:
                String id = mStatus.songId();
                // Music shows the page's song while that plays; else it plays the copy.
                if (id != null && !mPageSong.isPlaying()) {
                    FairMusic.playFromAllSongs(mActivity, id);
                    PlaylistHostActivity.openPlayer(mActivity);
                } else {
                    openMusic();
                }
                break;
            case NOT_KEPT:
                explain();
                break;
            case NONE:
                break;
        }
    }

    private void openMusic() {
        mTicket.hideNow();
        mWaitingForTag = 0;
        clearNewSongs();
        PlaylistHostActivity.open(mActivity);
        updateSoon();
    }

    // ---- Library, page song, player ----

    @Override
    public void onLibraryChanged() {
        updateSoon();
    }

    @Override
    public void onSongDeleted(String id) {
        mStatus.deleted(id);
        updateSoon();
    }

    @Override
    public void onCopyProgress(String id, int percent) {
        updateSoon();
    }

    @Override
    public void onPageSongChanged() {
        updateSoon();
    }

    @Override
    public void onEvents(Player player, Player.Events events) {
        updateSoon();
    }

    @Override
    public void keyboardObscuringChanged(boolean isObscuring) {
        updateSoon();
    }

    /** Browse came back to the front. */
    public void onResume() {
        updateSoon();
    }

    private void updateSoon() {
        mHandler.removeCallbacks(mUpdate);
        mHandler.post(mUpdate);
    }

    // ---- What shows ----

    private void update() {
        // Music may have opened the first song.
        if (FairPlayer.isOpen()) player();
        String id = mStatus.songId();
        mPageSong.setKept(id == null ? null : mLibrary.song(id));
        mShowSign.onResult(mStatus.sign());
        updateRecord();

        boolean isBare = mAddressFocus.get() || isFullscreen() || isKeyboardShown();
        mDock.setVisibility(isBare ? View.GONE : View.VISIBLE);
        mHint.setVisibility(showsHint() ? View.VISIBLE : View.GONE);
        boolean showsPlayer = !isBare && isMusicPlaying() && !mPageSong.isPlaying();
        if (mMiniPlayer != null) mMiniPlayer.setVisibility(showsPlayer ? View.VISIBLE : View.GONE);
        if (showsPlayer != mIsMiniPlayerShown) {
            mIsMiniPlayerShown = showsPlayer;
            mStacker.requestLayerUpdate(/* animate= */ false);
        }
        placeDock();
    }

    private void updateRecord() {
        boolean isPlayerMade = mMiniPlayer != null;
        FairSong song = isPlayerMade ? player().song() : null;
        if (mPageSong.isShown()) {
            mRecord.show(mPageSong.title(), mPageSong.credit(), mPageSong.cover());
        } else {
            if (song == null) song = newestKept();
            if (song == null) {
                mRecord.showNothing();
            } else {
                mRecord.show(song.title, song.artist, song.cover);
            }
        }
        mRecord.setSpinning(mPageSong.isPlaying() || isMusicPlaying());
        mRecord.setKeeping(
                mStatus.sign() == Sign.KEEPING
                        ? mStatus.songId() == null ? 0 : mLibrary.percentOf(mStatus.songId())
                        : -1);
        mRecord.setNewSongs(newSongs());
    }

    private FairSong newestKept() {
        List<String> newest = mLibrary.newestFirst();
        return newest.isEmpty() ? null : mLibrary.song(newest.get(0));
    }

    private boolean isMusicPlaying() {
        return mMiniPlayer != null && FairPlayer.get(mActivity).wantsToPlay();
    }

    private boolean isFullscreen() {
        return mFullscreen.getPersistentFullscreenMode();
    }

    private boolean isKeyboardShown() {
        return mKeyboard.isKeyboardObscuring(mDock);
    }

    private boolean isInFront() {
        return ApplicationStatus.getStateForActivity(mActivity) == ActivityState.RESUMED;
    }

    /** On a page of search results, until the first song is kept. */
    private boolean showsHint() {
        return !mIsHintClosed
                && mLibrary.isRead()
                && mLibrary.songs().isEmpty()
                && mTicket.getVisibility() != View.VISIBLE
                && mTab != null
                && !mTab.isNativePage()
                && FairPages.isSearch(mTab.getUrl());
    }

    private View createHint(Context context) {
        LinearLayout row = FairStyle.row(context);
        row.setBackgroundColor(context.getColor(R.color.fair_paper));
        row.setPaddingRelative(FairStyle.dp(context, 16), 0, FairStyle.dp(context, 4), 0);
        row.setClickable(true);
        row.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        TextView words =
                FairStyle.text(context, R.string.fair_home_hint, 15, R.color.fair_ink);
        int above = FairStyle.dp(context, 8);
        words.setPadding(0, above, 0, above);
        row.addView(words, FairStyle.rest());
        ImageButton close =
                FairStyle.iconButton(
                        context,
                        R.drawable.fair_ic_close,
                        R.string.fair_common_close,
                        R.color.fair_ink_secondary);
        close.setOnClickListener(
                view -> {
                    mIsHintClosed = true;
                    updateSoon();
                });
        row.addView(close, FairStyle.square(context, 48));
        row.setVisibility(View.GONE);
        return row;
    }

    // ---- With Chromium's bars ----

    /** Stands on the address bar, wherever that is: scrolled away, or gone. */
    private void placeDock() {
        int player = mIsMiniPlayerShown ? getHeight() : 0;
        int bars = Math.max(0, mControls.getBottomControlsHeight() - player);
        mDock.setTranslationY(mControls.getBottomControlOffset() - bars);
    }

    @Override
    public void onControlsOffsetChanged(
            int topOffset,
            int topControlsMinHeightOffset,
            boolean topControlsMinHeightChanged,
            int bottomOffset,
            int bottomControlsMinHeightOffset,
            boolean bottomControlsMinHeightChanged,
            boolean requestNewFrame,
            boolean isVisibilityForced) {
        placeDock();
    }

    @Override
    public void onBottomControlsHeightChanged(int height, int minHeight) {
        placeDock();
    }

    /** The mini player takes the place of Chromium's read-aloud player, which isn't in this app. */
    @Override
    public @LayerType int getType() {
        return LayerType.READ_ALOUD_PLAYER;
    }

    /** The bar under it then stays too, so a song never plays without its button. */
    @Override
    public @LayerScrollBehavior int getScrollBehavior() {
        return LayerScrollBehavior.NEVER_SCROLL_OFF;
    }

    @Override
    public int getHeight() {
        return FairStyle.dp(mActivity, FairMiniPlayerView.HEIGHT_DP);
    }

    @Override
    public @LayerVisibility int getLayerVisibility() {
        return mIsMiniPlayerShown ? LayerVisibility.VISIBLE : LayerVisibility.HIDDEN;
    }
}
