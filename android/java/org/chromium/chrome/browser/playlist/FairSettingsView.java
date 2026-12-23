/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.PorterDuff;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.TextView;

import androidx.annotation.StringRes;
import androidx.appcompat.widget.SwitchCompat;
import androidx.core.graphics.Insets;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.browsing_data.BraveClearBrowsingDataFragment;
import org.chromium.chrome.browser.browsing_data.ClearBrowsingDataFragment;
import org.chromium.chrome.browser.profiles.Profile;
import org.chromium.chrome.browser.profiles.ProfileManager;
import org.chromium.chrome.browser.settings.SettingsNavigationFactory;

import java.util.List;

/**
 * Music Browser: Settings: the songs kept and the unlock, Block ads, Language, Clear web history,
 * our other apps, About. The iPhone app's FairSettingsView.
 */
final class FairSettingsView extends LinearLayout {
    private static final int SIDE_DP = 16;
    private static final String PRIVACY =
            "https://shikherverma.com/fairapps/fairmusicbrowser/privacy";
    private static final String LICENCES = "chrome://credits";
    private static final String STORE = "https://play.google.com/store/apps/details?id=";

    private final Activity mActivity;
    private final Profile mProfile = ProfileManager.getLastUsedRegularProfile();
    private final FairUnlock mUnlock;
    private final LinearLayout mBar;
    private final LinearLayout mPage;

    /** Null in the list of all apps. */
    private TextView mCount;

    private ProgressBar mMeter;
    private LinearLayout mButtons;
    private TextView mUnlockButton;
    private TextView mRestoreButton;
    private TextView mMessage;
    private TextView mLanguage;

    /** An error is only told to who asked. */
    private boolean mHasRestored;

    FairSettingsView(Activity activity, boolean allApps, Runnable showAllApps, Runnable back) {
        super(activity);
        mActivity = activity;
        mUnlock = FairUnlock.get(activity);
        setOrientation(VERTICAL);

        mBar = FairStyle.row(activity);
        ImageButton button =
                FairStyle.iconButton(
                        activity, R.drawable.fair_ic_back, R.string.back, R.color.fair_system_text);
        int inset = FairStyle.dp(activity, 12);
        button.setPadding(inset, inset, inset, inset);
        button.setOnClickListener(view -> back.run());
        mBar.addView(button, FairStyle.square(activity, 48));
        addView(mBar, FairStyle.below(activity, 0));

        ScrollView scroll = new ScrollView(activity);
        scroll.setClipToPadding(false);
        mPage = FairStyle.column(activity);
        scroll.addView(mPage);
        addView(scroll, new LinearLayout.LayoutParams(FairStyle.match(), 0, 1));

        addTitle(allApps ? R.string.fair_settings_more_fair : R.string.fair_settings_title);
        if (allApps) {
            addApps(R.string.fair_more_fair_apps, FairCatalog.APPS);
            addApps(R.string.fair_more_fair_games, FairCatalog.GAMES);
        } else {
            addSongs();
            addPlaying();
            addApps(R.string.fair_settings_more_fair, FairCatalog.FIRST);
            LinearLayout block = (LinearLayout) mPage.getChildAt(mPage.getChildCount() - 1);
            block.addView(row(R.string.fair_settings_see_all, showAllApps));
            addAbout();
        }
        refresh();
    }

    /** The system's bars, in pixels. */
    void setBars(Insets bars) {
        setPadding(bars.left, bars.top, bars.right, 0);
        mPage.setPadding(0, 0, 0, bars.bottom + FairStyle.dp(getContext(), 32));
    }

    // ---- The blocks ----

    private void addTitle(@StringRes int words) {
        Context context = getContext();
        LinearLayout title = FairStyle.column(context);
        int side = FairStyle.dp(context, SIDE_DP);
        title.setPadding(side, FairStyle.dp(context, 2), side, FairStyle.dp(context, 18));
        title.addView(
                FairStyle.text(
                        context,
                        R.string.fair_home_overline,
                        12.5f,
                        R.color.fair_system_text_secondary),
                FairStyle.below(context, 0));
        TextView name = FairStyle.text(context, words, 32, R.color.fair_system_text);
        FairStyle.capped(name, 32, 1.6f);
        name.setAccessibilityHeading(true);
        title.addView(name, FairStyle.below(context, 0));
        mPage.addView(title, FairStyle.below(context, 0));
    }

    private void addSongs() {
        Context context = getContext();
        LinearLayout block = block();
        block.setShowDividers(SHOW_DIVIDER_NONE);
        int side = FairStyle.dp(context, SIDE_DP);
        block.setPadding(side, side, side, side);
        LinearLayout heading = FairStyle.row(context);
        heading.addView(
                FairStyle.icon(context, R.drawable.fair_ic_queue, R.color.fair_system_text),
                FairStyle.square(context, 20));
        TextView words =
                FairStyle.medium(
                        FairStyle.text(
                                context, R.string.fair_settings_kept, 14, R.color.fair_system_text));
        words.setAccessibilityHeading(true);
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 10));
        heading.addView(words, rest);
        block.addView(heading, FairStyle.below(context, 0));
        mCount = FairStyle.text(context, 14.5f, R.color.fair_system_text_secondary);
        block.addView(mCount, FairStyle.below(context, 6));

        mMeter = new ProgressBar(context, null, 0, android.R.style.Widget_Material_ProgressBar_Horizontal);
        mMeter.setProgressTintList(ColorStateList.valueOf(context.getColor(R.color.fair_system_text)));
        mMeter.setProgressBackgroundTintList(
                ColorStateList.valueOf(context.getColor(R.color.fair_system_line)));
        mMeter.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        LinearLayout.LayoutParams line = FairStyle.below(context, 8);
        line.height = FairStyle.dp(context, 4);
        block.addView(mMeter, line);

        boolean stacks = FairStyle.isLargeText(context);
        mButtons = stacks ? FairStyle.column(context) : FairStyle.row(context);
        mUnlockButton = button();
        mUnlockButton.setBackground(
                FairStyle.ripple(
                        context,
                        FairStyle.outline(
                                context,
                                R.color.fair_system_block,
                                R.color.fair_system_link,
                                1,
                                0)));
        mUnlockButton.setOnClickListener(view -> FairUnlockSheet.show(mActivity));
        mRestoreButton = button();
        mRestoreButton.setText(R.string.fair_settings_restore);
        mRestoreButton.setBackground(FairStyle.ripple(context, null));
        FairStyle.asButton(mRestoreButton, mRestoreButton.getText());
        mRestoreButton.setOnClickListener(view -> restore());
        mButtons.addView(mUnlockButton, stacks ? FairStyle.below(context, 0) : FairStyle.rest());
        mButtons.addView(mRestoreButton, stacks ? FairStyle.below(context, 8) : FairStyle.rest());
        block.addView(mButtons, FairStyle.below(context, 16));
        mMessage = FairStyle.text(context, 14, R.color.fair_system_text_secondary);
        mMessage.setAccessibilityLiveRegion(ACCESSIBILITY_LIVE_REGION_POLITE);
        block.addView(mMessage, FairStyle.below(context, 8));
    }

    private TextView button() {
        Context context = getContext();
        TextView button = FairStyle.text(context, 16, R.color.fair_system_link);
        FairStyle.capped(button, 16, 2);
        button.setGravity(Gravity.CENTER_VERTICAL);
        button.setMinHeight(FairStyle.dp(context, 48));
        int side = FairStyle.dp(context, SIDE_DP);
        int above = FairStyle.dp(context, 6);
        button.setPadding(side, above, side, above);
        return button;
    }

    private void addPlaying() {
        Context context = getContext();
        addHeading(R.string.fair_settings_playing);
        LinearLayout block = block();

        SwitchCompat toggle = new SwitchCompat(context);
        toggle.setChecked(FairAdBlocking.isOn());
        // 22 dp in a track of 28: the line around it isn't seen.
        GradientDrawable thumb = FairStyle.fill(context, R.color.fair_system_on_button, 14);
        thumb.setSize(FairStyle.dp(context, 28), FairStyle.dp(context, 28));
        thumb.setStroke(FairStyle.dp(context, 6), Color.TRANSPARENT);
        toggle.setThumbDrawable(thumb);
        GradientDrawable track = FairStyle.fill(context, R.color.fair_system_on_button, 14);
        track.setSize(FairStyle.dp(context, 50), FairStyle.dp(context, 28));
        toggle.setTrackDrawable(track);
        toggle.setSwitchMinWidth(FairStyle.dp(context, 50));
        toggle.setShowText(false);
        toggle.setSplitTrack(false);
        int[][] states = {{android.R.attr.state_checked}, {}};
        toggle.setTrackTintList(
                new ColorStateList(
                        states,
                        new int[] {
                            context.getColor(R.color.fair_system_on),
                            context.getColor(R.color.fair_system_disabled)
                        }));
        toggle.setTrackTintMode(PorterDuff.Mode.SRC_IN);
        // The row is the switch.
        toggle.setClickable(false);
        toggle.setFocusable(false);
        toggle.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        LinearLayout ads =
                line(
                        context.getString(R.string.fair_settings_ads),
                        context.getString(R.string.fair_settings_ads_helper));
        ads.addView(toggle);
        ads.setOnClickListener(
                view -> {
                    boolean isOn = !toggle.isChecked();
                    toggle.setChecked(isOn);
                    FairAdBlocking.set(mProfile, isOn);
                });
        ads.setAccessibilityDelegate(
                new View.AccessibilityDelegate() {
                    @Override
                    public void onInitializeAccessibilityNodeInfo(
                            View host, android.view.accessibility.AccessibilityNodeInfo info) {
                        super.onInitializeAccessibilityNodeInfo(host, info);
                        info.setClassName(android.widget.Switch.class.getName());
                        info.setCheckable(true);
                        info.setChecked(toggle.isChecked());
                    }
                });
        block.addView(ads);

        LinearLayout language =
                row(R.string.fair_settings_language, () -> FairLanguage.choose(mActivity, mProfile));
        mLanguage = value(language);
        block.addView(language);
        block.addView(row(R.string.fair_settings_clear_history, this::clearHistory));
    }

    private void addApps(@StringRes int heading, List<FairCatalog.Entry> entries) {
        Context context = getContext();
        addHeading(heading);
        LinearLayout block = block();
        for (FairCatalog.Entry entry : entries) {
            String name = context.getString(entry.mName);
            LinearLayout row = line(name, context.getString(entry.mTagline));
            View icon;
            if (entry.mIcon != 0) {
                ImageView picture = new ImageView(context);
                picture.setImageResource(entry.mIcon);
                picture.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
                icon = picture;
            } else {
                FairSleeveView sleeve = new FairSleeveView(context, 40);
                sleeve.show(name, null, "");
                icon = sleeve;
            }
            LinearLayout.LayoutParams place = FairStyle.square(context, 40);
            place.setMarginEnd(FairStyle.dp(context, 12));
            row.addView(icon, 0, place);
            addChevron(row);
            row.setOnClickListener(view -> openStore(entry));
            block.addView(row);
        }
    }

    private void addAbout() {
        Context context = getContext();
        addHeading(R.string.fair_settings_about);
        LinearLayout block = block();
        block.addView(row(R.string.fair_settings_privacy, () -> browse(PRIVACY)));
        block.addView(row(R.string.fair_settings_licences, () -> browse(LICENCES)));
        LinearLayout version =
                line(context.getString(R.string.fair_settings_version), null);
        TextView number = value(version);
        number.setText(FairStyle.numbers(version()));
        block.addView(version);
    }

    // ---- What they are made of ----

    private LinearLayout block() {
        LinearLayout block = FairStyle.column(getContext());
        block.setBackgroundColor(getContext().getColor(R.color.fair_system_block));
        block.setDividerDrawable(new Divider(getContext()));
        block.setShowDividers(SHOW_DIVIDER_MIDDLE);
        mPage.addView(block, FairStyle.below(getContext(), 0));
        return block;
    }

    private static final class Divider extends GradientDrawable {
        private Divider(Context context) {
            setColor(context.getColor(R.color.fair_system_line));
            setSize(0, Math.max(1, FairStyle.dp(context, 1)));
        }
    }

    private void addHeading(@StringRes int words) {
        Context context = getContext();
        TextView heading =
                FairStyle.medium(FairStyle.text(context, words, 14, R.color.fair_system_text));
        heading.setAccessibilityHeading(true);
        int side = FairStyle.dp(context, SIDE_DP);
        heading.setPadding(side, FairStyle.dp(context, 26), side, FairStyle.dp(context, 8));
        mPage.addView(heading, FairStyle.below(context, 0));
    }

    /** {@code detail} null for a row of one line. */
    private LinearLayout line(String title, String detail) {
        Context context = getContext();
        LinearLayout row = FairStyle.row(context);
        row.setMinimumHeight(FairStyle.dp(context, 56));
        int side = FairStyle.dp(context, SIDE_DP);
        int above = FairStyle.dp(context, 9);
        row.setPadding(side, above, side, above);
        LinearLayout words = FairStyle.column(context);
        TextView first = FairStyle.text(context, 16, R.color.fair_system_text);
        first.setText(title);
        words.addView(first, FairStyle.below(context, 0));
        if (detail != null) {
            TextView second = FairStyle.text(context, 12.5f, R.color.fair_system_text_secondary);
            second.setText(detail);
            words.addView(second, FairStyle.below(context, 0));
            row.setContentDescription(
                    context.getString(R.string.fair_song_row, title, detail));
            first.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
            second.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        }
        row.addView(words, FairStyle.rest());
        row.setBackground(FairStyle.rowRipple(context));
        return row;
    }

    private LinearLayout row(@StringRes int title, Runnable action) {
        LinearLayout row = line(getContext().getString(title), null);
        addChevron(row);
        row.setOnClickListener(view -> action.run());
        return row;
    }

    private void addChevron(LinearLayout row) {
        row.addView(
                FairStyle.icon(
                        getContext(), R.drawable.fair_ic_forward, R.color.fair_system_text_secondary),
                FairStyle.square(getContext(), 22));
    }

    /** At the end of its row; with large text under the title. */
    private TextView value(LinearLayout row) {
        Context context = getContext();
        TextView value = FairStyle.text(context, 16, R.color.fair_system_text_secondary);
        ViewGroup words = (ViewGroup) row.getChildAt(0);
        if (FairStyle.isLargeText(context)) {
            words.addView(value);
        } else {
            LinearLayout.LayoutParams place =
                    new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
            place.setMarginStart(FairStyle.dp(context, 12));
            row.addView(value, 1, place);
        }
        return value;
    }

    // ---- What they show ----

    void refresh() {
        if (mCount == null) return;
        Context context = getContext();
        FairSaveCount saves = FairSaveCount.get(context);
        boolean isUnlocked = mUnlock.isUnlocked();
        String count = FairMusic.number(saves.count());
        mCount.setText(
                FairStyle.numbers(
                        isUnlocked
                                ? context.getString(R.string.fair_settings_kept_unlimited, count)
                                : context.getString(
                                        R.string.fair_settings_kept_free,
                                        count,
                                        FairMusic.number(saves.limit()))));
        mMeter.setMax(saves.limit());
        mMeter.setProgress(Math.min(saves.count(), saves.limit()));
        mMeter.setVisibility(isUnlocked ? GONE : VISIBLE);
        mButtons.setVisibility(isUnlocked ? GONE : VISIBLE);
        String price = mUnlock.price();
        mUnlockButton.setText(
                price == null
                        ? context.getString(R.string.fair_settings_unlock)
                        : context.getString(R.string.fair_settings_unlock_buy, price));
        FairStyle.asButton(mUnlockButton, mUnlockButton.getText());
        boolean isBusy = mUnlock.isBusy();
        mRestoreButton.setEnabled(!isBusy);
        mRestoreButton.setAlpha(isBusy ? 0.5f : 1);
        int error = mUnlock.error();
        boolean tells = mHasRestored && !isUnlocked && !isBusy && error != 0;
        if (tells) mMessage.setText(error);
        mMessage.setVisibility(tells ? VISIBLE : GONE);
        mLanguage.setText(FairLanguage.current(context, mProfile));
    }

    private void restore() {
        mHasRestored = true;
        mUnlock.restore();
        refresh();
    }

    private String version() {
        try {
            PackageInfo app =
                    mActivity.getPackageManager().getPackageInfo(mActivity.getPackageName(), 0);
            return app.versionName + " (" + app.getLongVersionCode() + ")";
        } catch (PackageManager.NameNotFoundException impossible) {
            return "";
        }
    }

    // ---- Where they lead ----

    private void clearHistory() {
        SettingsNavigationFactory.createSettingsNavigation()
                .startSettings(
                        mActivity,
                        BraveClearBrowsingDataFragment.class,
                        ClearBrowsingDataFragment.createFragmentArgs(
                                mActivity.getClass().getName()));
    }

    /** In Browse, which shows when Settings and Music have gone. */
    private void browse(String address) {
        FairPages.open(mActivity, address);
        FairPages.showBrowse(mActivity);
    }

    private void openStore(FairCatalog.Entry entry) {
        Intent store = new Intent(Intent.ACTION_VIEW, Uri.parse(STORE + entry.mPackage));
        store.setPackage("com.android.vending");
        if (store.resolveActivity(mActivity.getPackageManager()) != null) {
            mActivity.startActivity(store);
        } else {
            browse(STORE + entry.mPackage);
        }
    }
}
