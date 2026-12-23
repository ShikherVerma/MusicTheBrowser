/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;
import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.StringRes;
import androidx.core.widget.NestedScrollView;
import androidx.lifecycle.Observer;

import com.google.android.material.bottomsheet.BottomSheetDialog;

import org.chromium.chrome.R;

import java.lang.ref.WeakReference;
import java.util.List;

/**
 * Music Browser: the one purchase. It opens from Settings and Music at any time, and by itself only
 * when {@link FairUnlock#shouldPresentAfterRefusedSave} allows it. The iPhone app's FairUnlockView.
 */
public final class FairUnlockSheet {
    private static final int COVER_DP = 80;
    private static final int GAP_DP = 12;
    private static final int SIDE_DP = 20;
    private static final int MOST_COVERS = 4;

    private static WeakReference<BottomSheetDialog> sOpen = new WeakReference<>(null);

    public static void show(Context context) {
        show(context, null);
    }

    /** {@code refused} is the title of the song that wasn't kept; null without one. */
    static void show(Context context, String refused) {
        Activity activity = FairStyle.activityOf(context);
        if (activity == null || activity.isFinishing() || activity.isDestroyed()) return;
        FairUnlock unlock = FairUnlock.get(activity);
        if (unlock.isUnlocked()) return;
        BottomSheetDialog open = sOpen.get();
        if (open != null && open.isShowing()) return;

        BottomSheetDialog dialog = FairSheet.dialog(activity);
        Sheet sheet = new Sheet(activity, refused, dialog::dismiss);
        dialog.setContentView(sheet);
        FairSheet.style(dialog, R.color.fair_system_page);
        Observer<Integer> observer = change -> sheet.refresh();
        FairSaveCount saves = FairSaveCount.get(activity);
        saves.changes().observeForever(observer);
        unlock.changes().observeForever(observer);
        dialog.setOnDismissListener(
                closed -> {
                    saves.changes().removeObserver(observer);
                    unlock.changes().removeObserver(observer);
                    sOpen.clear();
                });
        dialog.show();
        sOpen = new WeakReference<>(dialog);
        unlock.connect();
    }

    private static final class Sheet extends NestedScrollView {
        private final FairUnlock mUnlock;
        private final Runnable mClose;
        private final TextView mCount;
        private final TextView mBuyWords;
        private final LinearLayout mBuy;
        private final TextView mRestore;
        private final TextView mError;

        private Sheet(Activity activity, String refused, Runnable close) {
            super(activity);
            mUnlock = FairUnlock.get(activity);
            mClose = close;
            int side = FairStyle.dp(activity, SIDE_DP);
            LinearLayout column = FairStyle.column(activity);
            column.setPadding(side, FairStyle.dp(activity, 10), side, FairStyle.dp(activity, 12));
            addView(column);

            View grabber = new View(activity);
            grabber.setBackground(
                    FairStyle.fill(activity, R.color.fair_system_disabled, 2));
            LinearLayout.LayoutParams small =
                    new LinearLayout.LayoutParams(
                            FairStyle.dp(activity, 36), FairStyle.dp(activity, 4));
            small.gravity = Gravity.CENTER_HORIZONTAL;
            column.addView(grabber, small);

            TextView notNow = link(R.string.fair_unlock_not_now);
            notNow.setOnClickListener(view -> close.run());
            column.addView(notNow, own(0));
            column.addView(
                    FairStyle.text(
                            activity,
                            R.string.fair_home_overline,
                            12.5f,
                            R.color.fair_system_text_secondary),
                    FairStyle.below(activity, 4));
            TextView title =
                    FairStyle.text(
                            activity, R.string.fair_unlock_title, 28, R.color.fair_system_text);
            FairStyle.capped(title, 28, 1.6f);
            title.setAccessibilityHeading(true);
            column.addView(title, FairStyle.below(activity, 0));
            View covers = covers(refused);
            if (covers != null) column.addView(covers, FairStyle.below(activity, 16));

            mCount = FairStyle.text(activity, 14.5f, R.color.fair_system_text_secondary);
            column.addView(mCount, FairStyle.below(activity, 12));
            FairSaveCount saves = FairSaveCount.get(activity);
            if (refused != null || saves.count() >= saves.limit()) {
                TextView calm = FairStyle.text(activity, 15.5f, R.color.fair_system_text);
                String count = FairMusic.number(saves.count());
                calm.setText(
                        refused == null || refused.isEmpty()
                                ? activity.getString(
                                        R.string.fair_unlock_reassure_no_title, count)
                                : activity.getString(
                                        R.string.fair_unlock_reassure,
                                        count,
                                        FairStyle.nameInSentence(refused)));
                column.addView(calm, FairStyle.below(activity, 9));
            }
            column.addView(
                    FairStyle.text(
                            activity, R.string.fair_unlock_body, 15.5f, R.color.fair_system_text),
                    FairStyle.below(activity, 9));
            column.addView(
                    FairStyle.text(
                            activity,
                            R.string.fair_unlock_terms,
                            14,
                            R.color.fair_system_text_secondary),
                    FairStyle.below(activity, 6));
            mError = FairStyle.text(activity, 14, R.color.fair_system_error);
            mError.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
            column.addView(mError, FairStyle.below(activity, 12));

            mBuy = FairStyle.row(activity);
            mBuy.setMinimumHeight(FairStyle.dp(activity, 60));
            mBuy.setPadding(
                    FairStyle.dp(activity, 16),
                    FairStyle.dp(activity, 8),
                    FairStyle.dp(activity, 16),
                    FairStyle.dp(activity, 8));
            mBuy.setBackground(
                    FairStyle.ripple(
                            activity, FairStyle.fill(activity, R.color.fair_system_button, 0)));
            mBuyWords = FairStyle.text(activity, 16, R.color.fair_system_on_button);
            FairStyle.capped(mBuyWords, 16, 2);
            mBuy.addView(mBuyWords, FairStyle.rest());
            ImageView lock =
                    FairStyle.icon(
                            activity, R.drawable.fair_ic_unlock, R.color.fair_system_on_button);
            mBuy.addView(lock, FairStyle.square(activity, 22));
            mBuy.setOnClickListener(view -> mUnlock.purchase(activity));
            column.addView(mBuy, FairStyle.below(activity, 20));

            mRestore = link(R.string.fair_settings_restore);
            mRestore.setOnClickListener(view -> mUnlock.restore());
            column.addView(mRestore, own(0));
            refresh();
        }

        private LinearLayout.LayoutParams own(int topDp) {
            LinearLayout.LayoutParams place =
                    new LinearLayout.LayoutParams(FairStyle.wrap(), FairStyle.wrap());
            place.topMargin = FairStyle.dp(getContext(), topDp);
            return place;
        }

        private TextView link(@StringRes int label) {
            Context context = getContext();
            TextView link = FairStyle.text(context, label, 16, R.color.fair_system_link);
            FairStyle.capped(link, 16, 2);
            link.setMinHeight(FairStyle.dp(context, 48));
            link.setGravity(Gravity.CENTER_VERTICAL);
            link.setBackground(FairStyle.ripple(context, null));
            FairStyle.asButton(link, link.getText());
            return link;
        }

        /** The newest songs, and at the limit the one that wasn't kept. As many as the phone's width holds. */
        private View covers(String refused) {
            Context context = getContext();
            int width = context.getResources().getConfiguration().screenWidthDp - 2 * SIDE_DP;
            int room =
                    Math.max(
                            1, Math.min(MOST_COVERS, (width + GAP_DP) / (COVER_DP + GAP_DP)));
            List<FairSong> songs =
                    FairMusic.lately(
                            FairLibrary.get(context), refused == null ? room : room - 1);
            if (songs.isEmpty() && refused == null) return null;
            LinearLayout row = new LinearLayout(context);
            for (FairSong song : songs) {
                FairSleeveView cover = new FairSleeveView(context, COVER_DP);
                cover.show(song);
                row.addView(cover, next(row));
            }
            if (refused != null) row.addView(notKept(), next(row));
            row.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            return row;
        }

        private LinearLayout.LayoutParams next(LinearLayout row) {
            LinearLayout.LayoutParams place = FairStyle.square(getContext(), COVER_DP);
            if (row.getChildCount() > 0) place.setMarginStart(FairStyle.dp(getContext(), GAP_DP));
            return place;
        }

        private View notKept() {
            Context context = getContext();
            GradientDrawable dashed = new GradientDrawable();
            dashed.setStroke(
                    FairStyle.dp(context, 1.5f),
                    ColorStateList.valueOf(context.getColor(R.color.fair_system_text_secondary)),
                    FairStyle.dp(context, 4),
                    FairStyle.dp(context, 4));
            FrameLayout place = new FrameLayout(context);
            place.setBackground(dashed);
            TextView words =
                    FairStyle.text(
                            context,
                            R.string.fair_unlock_not_kept,
                            12.5f,
                            R.color.fair_system_text_secondary);
            FairStyle.capped(words, 12.5f, 1.2f);
            words.setTextAlignment(TEXT_ALIGNMENT_CENTER);
            FrameLayout.LayoutParams middle =
                    new FrameLayout.LayoutParams(FairStyle.match(), FairStyle.wrap());
            middle.gravity = Gravity.CENTER;
            place.addView(words, middle);
            return place;
        }

        private void refresh() {
            if (mUnlock.isUnlocked()) {
                mClose.run();
                return;
            }
            Context context = getContext();
            FairSaveCount saves = FairSaveCount.get(context);
            mCount.setText(
                    FairStyle.numbers(
                            context.getString(
                                    R.string.fair_unlock_count,
                                    FairMusic.number(Math.min(saves.count(), saves.limit())),
                                    FairMusic.number(saves.limit()))));
            String price = mUnlock.price();
            boolean isBusy = mUnlock.isBusy();
            String label;
            if (price == null) {
                label =
                        context.getString(
                                isBusy
                                        ? R.string.fair_settings_unlock
                                        : R.string.fair_unlock_no_price);
            } else {
                label =
                        isBusy
                                ? context.getString(R.string.fair_unlock_buying)
                                : context.getString(R.string.fair_settings_unlock_buy, price);
            }
            mBuyWords.setText(label);
            FairStyle.asButton(mBuy, label);
            mBuy.setEnabled(price != null && !isBusy);
            mBuy.setAlpha(mBuy.isEnabled() ? 1 : 0.5f);
            mRestore.setEnabled(!isBusy);
            mRestore.setAlpha(isBusy ? 0.5f : 1);
            int error = mUnlock.error();
            mError.setVisibility(error == 0 ? GONE : VISIBLE);
            if (error != 0) mError.setText(error);
        }
    }

    private FairUnlockSheet() {}
}
