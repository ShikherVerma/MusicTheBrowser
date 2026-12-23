/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.PopupWindow;
import android.widget.ScrollView;
import android.widget.TextView;

import androidx.annotation.StringRes;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

import org.chromium.chrome.R;

/** Music Browser: the menu behind the three dots, in Music and in the player. */
final class FairMenu {
    private static final int WIDTH_DP = 210;
    private static final int ROW_DP = 48;

    private final Context mContext;
    private final LinearLayout mRows;
    private final PopupWindow mWindow;

    FairMenu(Context context) {
        mContext = context;
        mRows = FairStyle.column(context);
        int end = FairStyle.dp(context, 8);
        mRows.setPadding(0, end, 0, end);
        ScrollView scroll = new ScrollView(context);
        scroll.setBackground(FairStyle.fill(context, R.color.fair_raised, 14));
        scroll.setClipToOutline(true);
        scroll.addView(mRows);
        int width = Math.round(WIDTH_DP * Math.min(1.35f, FairStyle.textScale(context)));
        mWindow =
                new PopupWindow(
                        scroll,
                        FairStyle.dp(context, width),
                        FairStyle.wrap(),
                        /* focusable= */ true);
        mWindow.setElevation(FairStyle.dp(context, 8));
        mWindow.setOverlapAnchor(true);
    }

    FairMenu item(@StringRes int label, Runnable action) {
        return item(mContext.getString(label), /* isChosen= */ false, action);
    }

    /** {@code isChosen} for the one of several that is on now. */
    FairMenu item(CharSequence label, boolean isChosen, Runnable action) {
        LinearLayout row = FairStyle.row(mContext);
        int side = FairStyle.dp(mContext, 18);
        int above = FairStyle.dp(mContext, 8);
        row.setPadding(side, above, side, above);
        row.setMinimumHeight(FairStyle.dp(mContext, ROW_DP));
        row.setBackground(FairStyle.rowRipple(mContext));
        TextView words = FairStyle.text(mContext, 16, R.color.fair_ink);
        words.setText(label);
        row.addView(words, FairStyle.rest());
        if (isChosen) {
            ImageView check =
                    FairStyle.icon(mContext, R.drawable.fair_ic_check, R.color.fair_accent);
            row.addView(check, FairStyle.square(mContext, 22));
        }
        row.setOnClickListener(
                view -> {
                    mWindow.dismiss();
                    action.run();
                });
        FairStyle.asButton(row, label);
        row.setSelected(isChosen);
        mRows.addView(row, FairStyle.below(mContext, 0));
        return this;
    }

    /** What the choices are about. */
    FairMenu heading(@StringRes int label) {
        TextView words = FairStyle.text(mContext, label, 13, R.color.fair_ink_secondary);
        int side = FairStyle.dp(mContext, 18);
        words.setPadding(side, FairStyle.dp(mContext, 8), side, FairStyle.dp(mContext, 4));
        words.setAccessibilityHeading(true);
        mRows.addView(words, FairStyle.below(mContext, 0));
        return this;
    }

    void showAt(View anchor) {
        if (!anchor.isAttachedToWindow()) return;
        View content = mWindow.getContentView();
        View window = anchor.getRootView();
        content.measure(
                View.MeasureSpec.makeMeasureSpec(mWindow.getWidth(), View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED));
        int[] place = new int[2];
        anchor.getLocationInWindow(place);
        WindowInsetsCompat insets = ViewCompat.getRootWindowInsets(anchor);
        Insets bars =
                insets == null
                        ? Insets.NONE
                        : insets.getInsets(WindowInsetsCompat.Type.systemBars());
        int edge = FairStyle.dp(mContext, 8);
        int bottom = window.getHeight() - bars.bottom - edge;
        int height = content.getMeasuredHeight();
        if (place[1] + height <= bottom) {
            mWindow.showAsDropDown(anchor, 0, 0, Gravity.TOP | Gravity.END);
            return;
        }
        // From a button low on the screen it goes up, with all its choices.
        int top = Math.max(bars.top + edge, bottom - height);
        mWindow.setHeight(Math.min(height, bottom - top));
        int side =
                FairStyle.isRtl(mContext)
                        ? place[0]
                        : place[0] + anchor.getWidth() - mWindow.getWidth();
        mWindow.showAtLocation(anchor, Gravity.TOP | Gravity.LEFT, Math.max(edge, side), top);
    }
}
