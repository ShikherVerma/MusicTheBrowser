/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.res.Configuration;
import android.graphics.Color;
import android.view.Window;
import android.widget.FrameLayout;

import androidx.activity.OnBackPressedCallback;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;

import org.chromium.base.supplier.OneshotSupplier;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.init.ActivityProfileProvider;
import org.chromium.chrome.browser.init.AsyncInitializationActivity;
import org.chromium.chrome.browser.profiles.ProfileProvider;

/** Music Browser: Settings, and the list of all our apps behind them ({@link FairSettingsView}). */
public class FairSettingsActivity extends AsyncInitializationActivity {
    private final OnBackPressedCallback mBack =
            new OnBackPressedCallback(/* enabled= */ false) {
                @Override
                public void handleOnBackPressed() {
                    show(/* allApps= */ false);
                }
            };

    private FrameLayout mScreen;

    /** Null until the browser has started. */
    private FairSettingsView mSettings;

    private boolean mShowsAllApps;
    private Insets mBars = Insets.NONE;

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
        setTitle(R.string.fair_settings_title);
        paintWindow();
        ViewCompat.setOnApplyWindowInsetsListener(
                mScreen,
                (view, insets) -> {
                    mBars =
                            insets.getInsets(
                                    WindowInsetsCompat.Type.systemBars()
                                            | WindowInsetsCompat.Type.displayCutout());
                    if (mSettings != null) mSettings.setBars(mBars);
                    return WindowInsetsCompat.CONSUMED;
                });
        getOnBackPressedDispatcher().addCallback(this, mBack);
        onInitialLayoutInflationComplete();
    }

    private void paintWindow() {
        mScreen.setBackgroundColor(getColor(R.color.fair_system_page));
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
        FairSaveCount.get(this).changes().observe(this, count -> refresh());
        FairUnlock unlock = FairUnlock.get(this);
        unlock.changes().observe(this, change -> refresh());
        // The price, when it couldn't be asked for before.
        if (!unlock.isUnlocked() && unlock.price() == null) unlock.connect();
        show(mShowsAllApps);
    }

    private void show(boolean allApps) {
        mShowsAllApps = allApps;
        mBack.setEnabled(allApps);
        mScreen.removeAllViews();
        mSettings =
                new FairSettingsView(
                        this,
                        allApps,
                        () -> show(/* allApps= */ true),
                        () -> getOnBackPressedDispatcher().onBackPressed());
        mSettings.setBars(mBars);
        mScreen.addView(
                mSettings, new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.match()));
    }

    private void refresh() {
        if (mSettings != null) mSettings.refresh();
    }

    @Override
    public void onResumeWithNative() {
        super.onResumeWithNative();
        refresh();
    }

    @Override
    public void performOnConfigurationChanged(Configuration configuration) {
        super.performOnConfigurationChanged(configuration);
        if (mScreen == null) return;
        paintWindow();
        if (mSettings != null) show(mShowsAllApps);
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
