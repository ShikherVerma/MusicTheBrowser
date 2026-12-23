/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.res.ColorStateList;
import android.content.res.Configuration;
import android.content.res.Resources;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.InsetDrawable;
import android.graphics.drawable.RippleDrawable;
import android.text.Spannable;
import android.text.SpannableStringBuilder;
import android.text.TextUtils;
import android.text.style.TypefaceSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.annotation.ColorRes;
import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;
import androidx.appcompat.widget.TooltipCompat;
import androidx.core.content.res.ResourcesCompat;

import org.chromium.chrome.R;

/** Music Browser: the pieces every screen of ours is made of. */
public final class FairStyle {
    /** From here on rows of buttons stack instead of standing side by side. */
    private static final float LARGE_TEXT = 1.5f;

    /** The least a finger needs. */
    private static final int TOUCH_DP = 48;

    public static int dp(Context context, float value) {
        return Math.round(value * context.getResources().getDisplayMetrics().density);
    }

    public static float textScale(Context context) {
        return context.getResources().getConfiguration().fontScale;
    }

    public static boolean isLargeText(Context context) {
        return textScale(context) >= LARGE_TEXT;
    }

    public static boolean isNight(Context context) {
        return (context.getResources().getConfiguration().uiMode
                        & Configuration.UI_MODE_NIGHT_MASK)
                == Configuration.UI_MODE_NIGHT_YES;
    }

    public static boolean isRtl(Context context) {
        return context.getResources().getConfiguration().getLayoutDirection()
                == View.LAYOUT_DIRECTION_RTL;
    }

    /** Null when {@code context} belongs to none. */
    public static Activity activityOf(Context context) {
        Context current = context;
        while (current instanceof ContextWrapper) {
            if (current instanceof Activity) return (Activity) current;
            current = ((ContextWrapper) current).getBaseContext();
        }
        return null;
    }

    // ---- Text ----

    /** Titles: Newsreader; scripts it doesn't have come from the phone's own font. */
    public static Typeface serif(Context context) {
        try {
            Typeface font = ResourcesCompat.getFont(context, R.font.fair_newsreader_medium);
            if (font != null) return font;
        } catch (Resources.NotFoundException unavailable) {
            // The phone's own.
        }
        return Typeface.SERIF;
    }

    public static TextView text(Context context, float sp, @ColorRes int color) {
        TextView view = new TextView(context);
        prepare(view, sp, color);
        return view;
    }

    private static void prepare(TextView view, float sp, @ColorRes int color) {
        Context context = view.getContext();
        view.setTextSize(sp);
        view.setTextColor(context.getColor(color));
        view.setTextAlignment(View.TEXT_ALIGNMENT_VIEW_START);
        // By default the first letter decides: an Arabic line that starts with a Latin name would
        // run from left to right. A line with no Arabic or Hebrew in it still does.
        if (isRtl(context)) view.setTextDirection(View.TEXT_DIRECTION_ANY_RTL);
    }

    /** A song's or playlist's name that may run the other way than the sentence it is put in. */
    public static String nameInSentence(String name) {
        // First strong isolate, pop directional isolate.
        return "\u2068" + name + "\u2069";
    }

    public static TextView text(
            Context context, @StringRes int string, float sp, @ColorRes int color) {
        TextView view = text(context, sp, color);
        view.setText(string);
        return view;
    }

    public static TextView serifText(Context context, float sp, @ColorRes int color) {
        TextView view = new SerifView(context);
        prepare(view, sp, color);
        view.setTypeface(serif(context));
        view.setIncludeFontPadding(false);
        return view;
    }

    /**
     * The serif's lines are set tight. A letter with two marks above it, as Vietnamese capitals have,
     * is higher than its line and would be cut there: only such a text gets the room for it.
     */
    private static final class SerifView extends TextView {
        private final Rect mInk = new Rect();
        private int mRoom;

        private SerifView(Context context) {
            super(context);
        }

        @Override
        protected void onTextChanged(CharSequence text, int start, int before, int after) {
            super.onTextChanged(text, start, before, after);
            // The first text comes while the view is still being made.
            if (mInk != null) makeRoom();
        }

        @Override
        protected void onMeasure(int width, int height) {
            makeRoom();
            super.onMeasure(width, height);
        }

        private void makeRoom() {
            String text = getText().toString();
            getPaint().getTextBounds(text, 0, text.length(), mInk);
            int room = Math.max(0, getPaint().getFontMetricsInt().ascent - mInk.top);
            if (room == mRoom) return;
            int above = getPaddingTop() - mRoom + room;
            mRoom = room;
            setPaddingRelative(getPaddingStart(), above, getPaddingEnd(), getPaddingBottom());
        }
    }

    public static TextView heading(Context context, @StringRes int string, float sp) {
        TextView view = serifText(context, sp, R.color.fair_ink);
        view.setText(string);
        view.setAccessibilityHeading(true);
        return view;
    }

    public static <T extends TextView> T medium(T view) {
        view.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        return view;
    }

    public static <T extends TextView> T oneLine(T view) {
        view.setSingleLine(true);
        view.setEllipsize(TextUtils.TruncateAt.END);
        return view;
    }

    /** Text in a place that can't grow for ever follows the phone's text size up to this. */
    public static <T extends TextView> T capped(T view, float sp, float maximumScale) {
        Context context = view.getContext();
        float full =
                TypedValue.applyDimension(
                        TypedValue.COMPLEX_UNIT_SP, sp, context.getResources().getDisplayMetrics());
        view.setTextSize(
                TypedValue.COMPLEX_UNIT_PX,
                Math.min(full, sp * maximumScale * context.getResources().getDisplayMetrics().density));
        return view;
    }

    /** Numbers in the fixed-width font, as on the iPhone; the words around them stay as they are. */
    public static CharSequence numbers(String text) {
        SpannableStringBuilder styled = new SpannableStringBuilder(text);
        int start = -1;
        for (int i = 0; i <= text.length(); i++) {
            boolean isNumber =
                    i < text.length()
                            && (Character.isDigit(text.charAt(i))
                                    || (start >= 0
                                            && i + 1 < text.length()
                                            && !Character.isLetter(text.charAt(i))
                                            && Character.isDigit(text.charAt(i + 1))));
            if (isNumber && start < 0) start = i;
            if (!isNumber && start >= 0) {
                styled.setSpan(
                        new TypefaceSpan("monospace"),
                        start,
                        i,
                        Spannable.SPAN_EXCLUSIVE_EXCLUSIVE);
                start = -1;
            }
        }
        return styled;
    }

    // ---- Shapes ----

    public static GradientDrawable fill(Context context, @ColorRes int color, float radiusDp) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(context.getColor(color));
        shape.setCornerRadius(dp(context, radiusDp));
        return shape;
    }

    public static GradientDrawable outline(
            Context context, @ColorRes int fill, @ColorRes int line, float lineDp, float radiusDp) {
        GradientDrawable shape = fill(context, fill, radiusDp);
        shape.setStroke(Math.max(1, dp(context, lineDp)), context.getColor(line));
        return shape;
    }

    /** {@code content} null for a borderless one. */
    public static Drawable ripple(Context context, Drawable content) {
        return new RippleDrawable(touch(context), content, null);
    }

    /** For rows as wide as the screen. */
    public static Drawable rowRipple(Context context) {
        return new RippleDrawable(touch(context), null, new ColorDrawable(Color.WHITE));
    }

    private static ColorStateList touch(Context context) {
        int ink = context.getColor(R.color.fair_ink);
        return ColorStateList.valueOf(
                Color.argb(31, Color.red(ink), Color.green(ink), Color.blue(ink)));
    }

    // ---- Buttons ----

    public static ImageView icon(
            Context context, @DrawableRes int image, @ColorRes int color) {
        ImageView view = new ImageView(context);
        view.setImageResource(image);
        view.setImageTintList(ColorStateList.valueOf(context.getColor(color)));
        view.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        return view;
    }

    public static ImageButton iconButton(
            Context context, @DrawableRes int image, @StringRes int label, @ColorRes int color) {
        ImageButton button = new ImageButton(context);
        button.setScaleType(ImageView.ScaleType.FIT_CENTER);
        button.setBackground(ripple(context, null));
        setIcon(button, image, label);
        button.setImageTintList(ColorStateList.valueOf(context.getColor(color)));
        return button;
    }

    public static void setIcon(ImageButton button, @DrawableRes int image, @StringRes int label) {
        button.setImageResource(image);
        button.setContentDescription(button.getContext().getString(label));
        TooltipCompat.setTooltipText(button, button.getContentDescription());
    }

    /** A button in the shape of a pill: words and an icon after or before them. */
    public static LinearLayout pill(
            Context context,
            @StringRes int label,
            @DrawableRes int image,
            boolean isFilled,
            boolean iconFirst,
            float sp,
            int heightDp) {
        int color = isFilled ? R.color.fair_paper : R.color.fair_ink;
        LinearLayout pill = new LinearLayout(context);
        pill.setGravity(Gravity.CENTER_VERTICAL);
        int side = dp(context, 18);
        // A lower one is still as easy to hit.
        int around = dp(context, Math.max(0, TOUCH_DP - heightDp) / 2f);
        pill.setMinimumHeight(dp(context, heightDp) + 2 * around);
        Drawable shape =
                ripple(
                        context,
                        isFilled
                                ? fill(context, R.color.fair_ink, heightDp)
                                : outline(
                                        context,
                                        R.color.fair_paper,
                                        R.color.fair_ink,
                                        1.5f,
                                        heightDp));
        pill.setBackground(new InsetDrawable(shape, 0, around, 0, around));
        // After the background, which has a padding of its own.
        pill.setPadding(side, around + dp(context, 4), side, around + dp(context, 4));
        TextView words = capped(text(context, label, sp, color), sp, 2);
        ImageView icon = icon(context, image, color);
        int size = dp(context, 21);
        LinearLayout.LayoutParams iconSize = new LinearLayout.LayoutParams(size, size);
        if (iconFirst) {
            medium(words);
            iconSize.setMarginEnd(dp(context, 7));
            pill.addView(icon, iconSize);
            pill.addView(words);
        } else {
            iconSize.setMarginStart(dp(context, 28));
            // As wide as its words, until the screen is too narrow for them on one line.
            pill.addView(words, new LinearLayout.LayoutParams(wrap(), wrap(), 1));
            pill.addView(icon, iconSize);
        }
        asButton(pill, context.getString(label));
        return pill;
    }

    /** One button for a screen reader, whatever it is made of. */
    public static void asButton(View view, CharSequence label) {
        view.setClickable(true);
        view.setFocusable(true);
        view.setContentDescription(label);
        view.setAccessibilityDelegate(
                new View.AccessibilityDelegate() {
                    @Override
                    public void onInitializeAccessibilityNodeInfo(
                            View host, android.view.accessibility.AccessibilityNodeInfo info) {
                        super.onInitializeAccessibilityNodeInfo(host, info);
                        info.setClassName(android.widget.Button.class.getName());
                    }
                });
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i = 0; i < group.getChildCount(); i++) {
                group.getChildAt(i)
                        .setImportantForAccessibility(
                                View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            }
        }
    }

    // ---- Layout ----

    public static int match() {
        return ViewGroup.LayoutParams.MATCH_PARENT;
    }

    public static int wrap() {
        return ViewGroup.LayoutParams.WRAP_CONTENT;
    }

    public static LinearLayout column(Context context) {
        LinearLayout column = new LinearLayout(context);
        column.setOrientation(LinearLayout.VERTICAL);
        return column;
    }

    public static LinearLayout row(Context context) {
        LinearLayout row = new LinearLayout(context);
        row.setGravity(Gravity.CENTER_VERTICAL);
        return row;
    }

    /** As wide as its column, {@code topDp} below what is above it. */
    public static LinearLayout.LayoutParams below(Context context, float topDp) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(match(), wrap());
        params.topMargin = dp(context, topDp);
        return params;
    }

    /** The room a row's icons leave. */
    public static LinearLayout.LayoutParams rest() {
        return new LinearLayout.LayoutParams(0, wrap(), 1);
    }

    public static LinearLayout.LayoutParams square(Context context, float sideDp) {
        int side = dp(context, sideDp);
        return new LinearLayout.LayoutParams(side, side);
    }

    private FairStyle() {}
}
