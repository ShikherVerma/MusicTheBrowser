/* Copyright (c) 2023 The Brave Authors. All rights reserved.
 * This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at https://mozilla.org/MPL/2.0/. */

package org.chromium.chrome.browser.playlist;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import android.view.Window;
import android.widget.FrameLayout;

import androidx.activity.OnBackPressedCallback;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import androidx.media3.common.Player;

import org.chromium.base.supplier.OneshotSupplier;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.init.ActivityProfileProvider;
import org.chromium.chrome.browser.init.AsyncInitializationActivity;
import org.chromium.chrome.browser.profiles.ProfileProvider;

/**
 * Music Browser: Music: the library ({@link FairLibraryView}) and over it Now Playing ({@link
 * FairPlayerView}). Brave opens its library under this name, so the name stayed.
 */
public class PlaylistHostActivity extends AsyncInitializationActivity
        implements FairLibraryView.Host, FairLibrary.Listener, Player.Listener {
    private static final String SHOWS_PLAYER = "fair.shows_player";
    private static final long MOVE_MS = 200;

    private final FairLibraryView.State mState = new FairLibraryView.State();
    private final OnBackPressedCallback mBack =
            new OnBackPressedCallback(/* enabled= */ false) {
                @Override
                public void handleOnBackPressed() {
                    if (mPlayer != null) closePlayer();
                    else if (mLibrary != null) mLibrary.back();
                }
            };

    private FrameLayout mScreen;

    /** Null until the browser has started. */
    private FairLibraryView mLibrary;

    /** Null while the library shows. */
    private FairPlayerView mPlayer;

    private boolean mIsPlayerWanted;
    private Insets mBars = Insets.NONE;
    private int mKeyboard;

    /** Music, as it was left. */
    public static void open(Activity from) {
        from.startActivity(intent(from, /* showsPlayer= */ false));
    }

    /** Music with the player open. */
    static void openPlayer(Activity from) {
        from.startActivity(intent(from, /* showsPlayer= */ true));
    }

    static Intent intent(Context context, boolean showsPlayer) {
        Intent intent = new Intent(context, PlaylistHostActivity.class);
        intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        intent.putExtra(SHOWS_PLAYER, showsPlayer);
        return intent;
    }

    /** A page was opened from Music; it is in Browse. */
    static void leave(Context context) {
        Activity activity = FairStyle.activityOf(context);
        if (activity instanceof PlaylistHostActivity) activity.finish();
    }

    // ---- The window: our colours go on behind the system's bars ----

    @Override
    protected boolean shouldDrawEdgeToEdgeOnCreate() {
        return true;
    }

    @Override
    protected boolean wrapContentWithEdgeToEdgeLayout() {
        return false;
    }

    @Override
    protected boolean canColorStatusBarWithEdgeToEdgeHelper() {
        return false;
    }

    @Override
    protected void triggerLayoutInflation() {
        mScreen = new FrameLayout(this);
        setContentView(mScreen);
        paintWindow();
        ViewCompat.setOnApplyWindowInsetsListener(
                mScreen,
                (view, insets) -> {
                    Insets bars =
                            insets.getInsets(
                                    WindowInsetsCompat.Type.systemBars()
                                            | WindowInsetsCompat.Type.displayCutout());
                    if (!bars.equals(mBars)) {
                        mBars = bars;
                        showPlayerSoon();
                    }
                    mKeyboard = insets.getInsets(WindowInsetsCompat.Type.ime()).bottom;
                    placeLibrary();
                    return WindowInsetsCompat.CONSUMED;
                });
        // The player is made for the size of the window.
        mScreen.addOnLayoutChangeListener(
                (view, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom) -> {
                    if (right - left != oldRight - oldLeft || bottom - top != oldBottom - oldTop) {
                        showPlayerSoon();
                    }
                });
        getOnBackPressedDispatcher().addCallback(this, mBack);
        Bundle before = getSavedInstanceState();
        mIsPlayerWanted =
                before != null
                        ? before.getBoolean(SHOWS_PLAYER)
                        : getIntent().getBooleanExtra(SHOWS_PLAYER, false);
        onInitialLayoutInflationComplete();
    }

    private void paintWindow() {
        mScreen.setBackgroundColor(getColor(R.color.fair_paper));
        Window window = getWindow();
        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);
        window.setNavigationBarContrastEnforced(false);
        WindowInsetsControllerCompat bars =
                WindowCompat.getInsetsController(window, window.getDecorView());
        bars.setAppearanceLightStatusBars(!FairStyle.isNight(this));
        bars.setAppearanceLightNavigationBars(!FairStyle.isNight(this));
    }

    @Override
    public void finishNativeInitialization() {
        super.finishNativeInitialization();
        FairLibrary.get(this).addListener(this);
        FairPlayer.get(this).player().addListener(this);
        // From the notification after the app was closed, the last song is still to be opened.
        if (FairPlayer.canRestore()) FairPlayer.get(this).restoreLast();
        FairSaveCount.get(this).changes().observe(this, count -> refreshLibrary());
        FairUnlock.get(this).changes().observe(this, change -> refreshLibrary());
        makeScreens();
    }

    /** In the colours, the text size and the language of now. */
    private void makeScreens() {
        mScreen.removeAllViews();
        mPlayer = null;
        mLibrary = new FairLibraryView(this, mState, this);
        mScreen.addView(
                mLibrary, new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.match()));
        placeLibrary();
        showPlayerSoon();
        onStateChanged();
    }

    @Override
    public void performOnConfigurationChanged(Configuration configuration) {
        super.performOnConfigurationChanged(configuration);
        if (mScreen == null) return;
        paintWindow();
        if (mLibrary != null) makeScreens();
    }

    /** Kept when the phone turns dark or light, which makes this activity again. */
    @Override
    protected void onSaveInstanceState(Bundle state) {
        super.onSaveInstanceState(state);
        state.putBoolean(SHOWS_PLAYER, mIsPlayerWanted);
    }

    private void refreshLibrary() {
        if (mLibrary != null) mLibrary.refreshSoon();
    }

    private void placeLibrary() {
        if (mLibrary == null) return;
        mLibrary.setPadding(mBars.left, mBars.top, mBars.right, 0);
        mLibrary.setBottomInset(Math.max(mBars.bottom, mKeyboard));
    }

    // ---- The player ----

    private final Runnable mShowPlayer = this::showPlayer;

    private void showPlayerSoon() {
        mScreen.removeCallbacks(mShowPlayer);
        mScreen.post(mShowPlayer);
    }

    /** Makes the player for the window as it is now; slides it in when it wasn't there. */
    private void showPlayer() {
        if (mLibrary == null || isActivityFinishingOrDestroyed()) return;
        if (!mIsPlayerWanted || FairPlayer.get(this).song() == null) return;
        int width = mScreen.getWidth() - mBars.left - mBars.right;
        int height = mScreen.getHeight() - mBars.top - mBars.bottom;
        if (width <= 0 || height <= 0) return;
        FairPlayerView before = mPlayer;
        mPlayer =
                new FairPlayerView(
                        this,
                        width,
                        height,
                        mBars.left,
                        mBars.top,
                        mBars.right,
                        mBars.bottom,
                        this::closePlayer);
        mScreen.addView(
                mPlayer, new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.match()));
        if (before != null) {
            mScreen.removeView(before);
        } else if (ValueAnimator.areAnimatorsEnabled()) {
            mPlayer.setTranslationY(mScreen.getHeight());
            mPlayer.animate().translationY(0).setDuration(MOVE_MS);
        }
        mLibrary.setImportantForAccessibility(
                View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        onStateChanged();
    }

    private void closePlayer() {
        mIsPlayerWanted = false;
        if (mPlayer == null) return;
        FairPlayerView player = mPlayer;
        mPlayer = null;
        mLibrary.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        onStateChanged();
        if (!ValueAnimator.areAnimatorsEnabled()) {
            mScreen.removeView(player);
            return;
        }
        player.animate()
                .translationY(mScreen.getHeight())
                .setDuration(MOVE_MS)
                .withEndAction(() -> mScreen.removeView(player));
    }

    @Override
    public void openPlayer() {
        mIsPlayerWanted = true;
        showPlayer();
    }

    /** The song that was to be shown is open now, or the last one is gone. */
    private void followSong() {
        if (FairPlayer.get(this).song() == null) {
            closePlayerWithoutSong();
        } else if (mIsPlayerWanted && mPlayer == null) {
            showPlayerSoon();
        }
    }

    private void closePlayerWithoutSong() {
        if (mPlayer != null) closePlayer();
    }

    @Override
    public void onEvents(Player player, Player.Events events) {
        followSong();
    }

    @Override
    public void onLibraryChanged() {
        followSong();
    }

    // ---- Where Back goes ----

    /** The player, what is open in the library, Browse. */
    @Override
    public void onStateChanged() {
        mBack.setEnabled(mPlayer != null || (mLibrary != null && mLibrary.isNested()));
    }

    /** To Browse, which isn't there when Music was opened from its notification. */
    @Override
    public void close() {
        if (isTaskRoot()) {
            Intent browse = getPackageManager().getLaunchIntentForPackage(getPackageName());
            if (browse != null) startActivity(browse);
        }
        finish();
    }

    @Override
    public void onNewIntentWithNative(Intent intent) {
        super.onNewIntentWithNative(intent);
        if (intent.getBooleanExtra(SHOWS_PLAYER, false)) openPlayer();
    }

    @Override
    public void onResumeWithNative() {
        super.onResumeWithNative();
        // Whatever was kept shows here.
        FairBrowseController.clearNewSongs();
        refreshLibrary();
    }

    @Override
    public void onDestroy() {
        if (mLibrary != null) {
            FairLibrary.get(this).removeListener(this);
            FairPlayer.get(this).player().removeListener(this);
            FairUnlock.get(this).clearUnlockNotice();
        }
        super.onDestroy();
    }

    @Override
    public boolean shouldStartGpuProcess() {
        return true;
    }

    @Override
    protected OneshotSupplier<ProfileProvider> createProfileProvider() {
        return new ActivityProfileProvider(getLifecycleDispatcher());
    }
}
