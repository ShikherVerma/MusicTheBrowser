/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.os.Build;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;

import androidx.annotation.ColorRes;
import androidx.core.view.WindowCompat;

import com.google.android.material.bottomsheet.BottomSheetBehavior;
import com.google.android.material.bottomsheet.BottomSheetDialog;

import org.chromium.chrome.R;

/** Music Browser: the shape of our sheets: as high as what is in them, with round corners. */
final class FairSheet {
    static BottomSheetDialog dialog(Context context) {
        return new BottomSheetDialog(context, R.style.FairSheetTheme);
    }

    /** After {@code setContentView}. */
    static void style(BottomSheetDialog dialog, @ColorRes int color) {
        View sheet = dialog.findViewById(R.id.design_bottom_sheet);
        if (sheet == null) return;
        Context context = dialog.getContext();
        GradientDrawable paper = FairStyle.fill(context, color, 0);
        float corner = FairStyle.dp(context, 24);
        paper.setCornerRadii(new float[] {corner, corner, corner, corner, 0, 0, 0, 0});
        sheet.setBackground(paper);
        sheet.setClipToOutline(true);
        BottomSheetBehavior<View> behavior = BottomSheetBehavior.from(sheet);
        // What is behind it stays in sight, however long its list is.
        behavior.setMaxHeight(
                Math.round(0.9f * context.getResources().getDisplayMetrics().heightPixels));
        behavior.setSkipCollapsed(true);
        behavior.setState(BottomSheetBehavior.STATE_EXPANDED);
        reachScreenEdge(dialog.getWindow());
    }

    /** Down to the edge, behind the system's bar; the sheet's own padding keeps its content above. */
    private static void reachScreenEdge(Window window) {
        if (window == null) return;
        WindowCompat.setDecorFitsSystemWindows(window, false);
        WindowManager.LayoutParams place = window.getAttributes();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            place.setFitInsetsTypes(0);
        } else {
            place.flags |= WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN;
        }
        window.setAttributes(place);
    }

    private FairSheet() {}
}
