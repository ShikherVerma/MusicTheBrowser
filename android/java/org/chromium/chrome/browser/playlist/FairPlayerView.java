/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.ClipDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.LayerDrawable;
import android.media.MediaRouter2;
import android.os.Build;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.GestureDetector;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;

import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;
import androidx.core.view.ViewCompat;
import androidx.media3.common.Player;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.playlist.FairLibrary.KeepState;
import org.chromium.net.NetworkChangeNotifier;

import java.text.NumberFormat;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * Music Browser: Now Playing. Every part has a size from {@link FairPlayerLayout}, which knows the
 * window and the text size only, so nothing moves from song to song. The iPhone app's
 * FairNowPlayingView.
 */
final class FairPlayerView extends FrameLayout
        implements FairLibrary.Listener,
                Player.Listener,
                NetworkChangeNotifier.ConnectionTypeObserver {
    private static final long FOLLOW_MS = 250;
    private static final int SLIDER_STEPS = 1000;
    private static final float[] SPEEDS = {0.5f, 0.75f, 1, 1.25f, 1.5f, 2};
    private static final int WASH_RADIUS_DP = 520;
    private static final int WASH_ALPHA_LIGHT = 82;
    private static final int WASH_ALPHA_NIGHT = 115;

    private final Runnable mClose;
    private final FairPlayer mPlayer;
    private final FairLibrary mLibrary;
    private final FairPlayerLayout mSizes;

    /** Of the window without the system's bars, in pixels. */
    private final int mWidth;

    private final Runnable mFollow = this::follow;

    private final FairRecordView mRecord;
    private final FairSleeveView mCover;
    private final FairCovers mWash;
    private final TextView mFrom;
    private final TextView mTitle;
    private final TextView mArtist;
    private final SeekBar mSlider;
    private final TextView mPlayed;
    private final TextView mLeft;
    private final TextView mState;
    private final ImageButton mShuffle;
    private final ImageButton mPrevious;
    private final ImageButton mPlay;
    private final ImageButton mNext;
    private final ImageButton mRepeat;
    private final ImageButton mSleep;
    private final TextView mSleepLeft;
    private final LinearLayout mUpNext;

    private final GestureDetector mPulls;

    /** "Up next". */
    private View mCard;

    private List<String> mShownNext = new ArrayList<>();
    private boolean mIsSliding;

    /**
     * {@code width} and {@code height} are the window's without the system's bars, in pixels; the
     * paddings are those bars.
     */
    FairPlayerView(
            Context context,
            int width,
            int height,
            int left,
            int top,
            int right,
            int bottom,
            Runnable close) {
        super(context);
        mClose = close;
        mPlayer = FairPlayer.get(context);
        mLibrary = FairLibrary.get(context);
        float density = context.getResources().getDisplayMetrics().density;
        mWidth = width;
        mSizes =
                new FairPlayerLayout(
                        width / density, height / density, FairStyle.textScale(context));
        setBackgroundColor(context.getColor(R.color.fair_paper));
        // Taps don't reach the library behind it.
        setClickable(true);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);

        View wash = new View(context);
        addView(wash, new LayoutParams(FairStyle.match(), FairStyle.match()));
        mWash =
                new FairCovers(
                        context,
                        FairStyle.dp(context, 40),
                        cover -> wash.setBackground(washOf(FairCovers.averageColor(cover))));

        mFrom = FairStyle.oneLine(FairStyle.serifText(context, 16.5f, R.color.fair_ink));
        mTitle = FairStyle.serifText(context, 32, R.color.fair_ink);
        mArtist = FairStyle.oneLine(FairStyle.text(context, 17, R.color.fair_ink_secondary));
        mRecord =
                new FairRecordView(
                        context,
                        mSizes.cover * FairPlayerLayout.RECORD,
                        FairRecordDrawable.COVER_LABEL);
        mCover = new FairSleeveView(context, mSizes.cover);
        // This style turns round in a right-to-left language.
        mSlider = new SeekBar(context, null, 0, android.R.style.Widget_Material_SeekBar);
        mPlayed = time();
        mLeft = time();
        mState = FairStyle.oneLine(FairStyle.text(context, 14, R.color.fair_ink_secondary));
        mShuffle = control(R.drawable.fair_ic_shuffle, R.string.fair_shuffle_off, 25);
        mPrevious = control(R.drawable.fair_ic_previous, R.string.fair_previous, 40);
        mPlay = control(R.drawable.fair_ic_play, R.string.fair_play, 38);
        mNext = control(R.drawable.fair_ic_next, R.string.fair_next, 40);
        mRepeat = control(R.drawable.fair_ic_repeat, R.string.fair_repeat_off, 25);
        mSleep = control(R.drawable.fair_ic_moon, R.string.fair_player_sleep, 24);
        mSleepLeft = time();
        mUpNext = FairStyle.column(context);

        LinearLayout page = FairStyle.column(context);
        page.setPadding(left, top, right, 0);
        mPulls =
                new GestureDetector(
                        context,
                        new GestureDetector.SimpleOnGestureListener() {
                            @Override
                            public boolean onFling(
                                    MotionEvent from, MotionEvent to, float x, float y) {
                                return from != null && onPull(from, to, y);
                            }
                        });
        page.addView(
                bar(),
                new LinearLayout.LayoutParams(
                        FairStyle.match(), FairStyle.dp(context, FairPlayerLayout.TOP_BAR)));
        page.addView(
                mSizes.isWide ? sideBySide(bottom) : stacked(bottom),
                new LinearLayout.LayoutParams(FairStyle.match(), 0, 1));
        addView(page, new LayoutParams(FairStyle.match(), FairStyle.match()));
        refresh();
    }

    /** Up from Up next: the whole queue. Down from the cover: away with the player. */
    private boolean onPull(MotionEvent from, MotionEvent to, float speed) {
        float way = to.getRawY() - from.getRawY();
        boolean isUpright = Math.abs(way) > 2 * Math.abs(to.getRawX() - from.getRawX());
        if (!isUpright || Math.abs(way) < FairStyle.dp(getContext(), 60)) return false;
        if (way < 0 && speed < 0 && isIn(mCard, from)) {
            FairQueueSheet.show(getContext());
            return true;
        }
        if (way > 0 && speed > 0 && isIn(mCover, from)) {
            mClose.run();
            return true;
        }
        return false;
    }

    private static boolean isIn(View view, MotionEvent event) {
        Rect place = new Rect();
        int[] corner = new int[2];
        view.getLocationOnScreen(corner);
        place.set(
                corner[0],
                corner[1],
                corner[0] + view.getWidth(),
                corner[1] + view.getHeight());
        return place.contains((int) event.getRawX(), (int) event.getRawY());
    }

    /** Watches every touch; the buttons and the slider get them as before. */
    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        boolean isPulled = mPulls.onTouchEvent(event);
        if (isPulled && event.getActionMasked() == MotionEvent.ACTION_UP) {
            event.setAction(MotionEvent.ACTION_CANCEL);
        }
        return super.dispatchTouchEvent(event) || isPulled;
    }

    // ---- What it is made of ----

    private View bar() {
        Context context = getContext();
        LinearLayout bar = FairStyle.row(context);
        int side = FairStyle.dp(context, 4);
        bar.setPadding(side, 0, side, 0);
        ImageButton close = control(R.drawable.fair_ic_down, R.string.fair_player_close, 30);
        close.setOnClickListener(view -> mClose.run());
        bar.addView(close, FairStyle.square(context, 48));

        LinearLayout from = FairStyle.column(context);
        from.setGravity(Gravity.CENTER_HORIZONTAL);
        TextView above =
                FairStyle.medium(FairStyle.oneLine(FairStyle.text(context, 11, R.color.fair_ink_secondary)));
        FairStyle.capped(above, 11, 1.2f);
        above.setLetterSpacing(0.16f);
        above.setText(
                context.getString(R.string.fair_player_playing_from)
                        .toUpperCase(Locale.getDefault()));
        above.setGravity(Gravity.CENTER);
        above.setTextAlignment(TEXT_ALIGNMENT_CENTER);
        FairStyle.capped(mFrom, 16.5f, 1.2f);
        mFrom.setTextAlignment(TEXT_ALIGNMENT_CENTER);
        from.addView(above, FairStyle.below(context, 0));
        from.addView(mFrom, FairStyle.below(context, 0));
        bar.addView(from, FairStyle.rest());

        ImageButton more = control(R.drawable.fair_ic_more, R.string.fair_music_more, 24);
        more.setOnClickListener(view -> showMenu(more));
        bar.addView(more, FairStyle.square(context, 48));
        return bar;
    }

    private View cover() {
        Context context = getContext();
        FrameLayout sleeve = new FrameLayout(context);
        sleeve.setClipChildren(false);
        LayoutParams behind = new LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        behind.gravity = Gravity.START | Gravity.CENTER_VERTICAL;
        behind.setMarginStart(FairStyle.dp(context, mSizes.recordShift));
        sleeve.addView(mRecord, behind);
        mCover.setElevation(FairStyle.dp(context, 12));
        sleeve.addView(mCover, new LayoutParams(FairStyle.wrap(), FairStyle.wrap()));
        return sleeve;
    }

    /** The cover above the controls. Only on a very small screen or with large text it scrolls. */
    private View stacked(int bottom) {
        Context context = getContext();
        LinearLayout column = FairStyle.column(context);
        column.setClipChildren(false);
        LinearLayout.LayoutParams cover = FairStyle.square(context, mSizes.cover);
        cover.gravity = Gravity.CENTER_HORIZONTAL;
        cover.topMargin = FairStyle.dp(context, FairPlayerLayout.COVER_TOP);
        // The record looks out of the cover's own place.
        column.addView(cover(), cover);
        // What the cover and Up next leave goes between the cover and the title.
        column.addView(new View(context), new LinearLayout.LayoutParams(1, 0, 1));
        addControls(column);
        column.addView(upNext(bottom), FairStyle.below(context, FairPlayerLayout.CARD_TOP));
        return scrolling(column);
    }

    private View sideBySide(int bottom) {
        Context context = getContext();
        LinearLayout row = new LinearLayout(context);
        row.setClipChildren(false);
        LinearLayout.LayoutParams cover = FairStyle.square(context, mSizes.cover);
        cover.setMarginStart(FairStyle.dp(context, FairPlayerLayout.MARGIN));
        cover.setMarginEnd(FairStyle.dp(context, mSizes.recordShift));
        cover.topMargin = FairStyle.dp(context, FairPlayerLayout.COVER_TOP);
        row.addView(cover(), cover);
        LinearLayout column = FairStyle.column(context);
        addControls(column);
        column.addView(upNext(bottom), FairStyle.below(context, FairPlayerLayout.CARD_TOP));
        row.addView(scrolling(column), new LinearLayout.LayoutParams(0, FairStyle.match(), 1));
        return row;
    }

    private View scrolling(View content) {
        ScrollView scroll = new ScrollView(getContext());
        scroll.setFillViewport(true);
        scroll.setVerticalScrollBarEnabled(false);
        scroll.setClipChildren(false);
        scroll.addView(content);
        return scroll;
    }

    private void addControls(LinearLayout column) {
        Context context = getContext();
        int side = FairStyle.dp(context, FairPlayerLayout.MARGIN);
        LinearLayout names = FairStyle.column(context);
        names.setPadding(side, 0, side, 0);
        FairStyle.capped(mTitle, 32, 1.4f);
        // Two lines of it are what its place is made for.
        mTitle.setLineHeight(
                FairStyle.dp(context, 37 * Math.min(1.4f, FairStyle.textScale(context))));
        mTitle.setMaxLines(2);
        mTitle.setEllipsize(TextUtils.TruncateAt.END);
        mTitle.setAccessibilityHeading(true);
        names.addView(mTitle, FairStyle.below(context, 0));
        names.addView(mArtist, FairStyle.below(context, 3));
        column.addView(names, block(mSizes.titleBlock, FairPlayerLayout.TITLE_TOP));
        // The room above the buttons belongs to the times: "Try again" between them is a target.
        column.addView(
                slider(),
                block(
                        mSizes.scrubber + FairPlayerLayout.TRANSPORT_TOP,
                        FairPlayerLayout.SCRUBBER_TOP));
        column.addView(transport(), block(FairPlayerLayout.TRANSPORT, 0));
    }

    private LinearLayout.LayoutParams block(int height, int top) {
        LinearLayout.LayoutParams block = FairStyle.below(getContext(), top);
        block.height = FairStyle.dp(getContext(), height);
        return block;
    }

    private View slider() {
        Context context = getContext();
        LinearLayout column = FairStyle.column(context);
        int thumb = FairStyle.dp(context, 14);
        int side = FairStyle.dp(context, FairPlayerLayout.MARGIN);

        GradientDrawable track = FairStyle.fill(context, R.color.fair_line, 2);
        ClipDrawable played =
                new ClipDrawable(
                        FairStyle.fill(context, R.color.fair_ink, 2),
                        Gravity.LEFT,
                        ClipDrawable.HORIZONTAL);
        LayerDrawable line = new LayerDrawable(new Drawable[] {track, played});
        line.setId(0, android.R.id.background);
        line.setId(1, android.R.id.progress);
        for (int i = 0; i < 2; i++) {
            line.setLayerHeight(i, FairStyle.dp(context, 4));
            line.setLayerGravity(i, Gravity.CENTER_VERTICAL | Gravity.FILL_HORIZONTAL);
        }
        GradientDrawable knob = FairStyle.fill(context, R.color.fair_ink, 7);
        knob.setSize(thumb, thumb);
        mSlider.setProgressTintList(null);
        mSlider.setProgressBackgroundTintList(null);
        mSlider.setThumbTintList(null);
        mSlider.setProgressDrawable(line);
        mSlider.setThumb(knob);
        mSlider.setSplitTrack(false);
        mSlider.setThumbOffset(thumb / 2);
        mSlider.setPadding(side, 0, side, 0);
        mSlider.setMax(SLIDER_STEPS);
        mSlider.setContentDescription(context.getString(R.string.fair_position));
        mSlider.setOnSeekBarChangeListener(new Sliding());
        LinearLayout.LayoutParams bar =
                new LinearLayout.LayoutParams(FairStyle.match(), FairStyle.dp(context, 32));
        column.addView(mSlider, bar);

        FrameLayout times = new FrameLayout(context);
        times.setPadding(side, 0, side, 0);
        times.addView(mPlayed, at(Gravity.START));
        times.addView(mLeft, at(Gravity.END));
        mState.setOnClickListener(view -> keepAgain());
        LayoutParams middle = at(Gravity.CENTER_HORIZONTAL);
        middle.height = FairStyle.match();
        times.addView(mState, middle);
        column.addView(times, new LinearLayout.LayoutParams(FairStyle.match(), 0, 1));
        return column;
    }

    private static LayoutParams at(int gravity) {
        LayoutParams params = new LayoutParams(FairStyle.wrap(), FairStyle.wrap());
        params.gravity = gravity;
        return params;
    }

    /** Previous is on the left in every language: these are a player's buttons, not text. */
    private View transport() {
        Context context = getContext();
        LinearLayout row = FairStyle.row(context);
        row.setLayoutDirection(LAYOUT_DIRECTION_LTR);
        int side = FairStyle.dp(context, 20);
        row.setPadding(side, 0, side, 0);
        row.setClipToPadding(false);
        mShuffle.setOnClickListener(
                view -> {
                    FairQueue queue = mPlayer.queue();
                    if (queue == null) return;
                    mPlayer.setShuffled(!queue.isShuffled());
                    refresh();
                });
        mPrevious.setOnClickListener(view -> mPlayer.player().seekToPrevious());
        mPlay.setOnClickListener(view -> mPlayer.togglePlaying());
        mNext.setOnClickListener(view -> mPlayer.next());
        mRepeat.setOnClickListener(view -> mPlayer.setRepeatMode(nextRepeatMode()));
        mPlay.setBackground(
                FairStyle.ripple(context, FairStyle.fill(context, R.color.fair_ink, 38)));
        mPlay.setImageTintList(ColorStateList.valueOf(context.getColor(R.color.fair_paper)));
        mPlay.setElevation(FairStyle.dp(context, 6));
        ImageButton[] buttons = {mShuffle, mPrevious, mPlay, mNext, mRepeat};
        for (ImageButton button : buttons) {
            if (row.getChildCount() > 0) {
                row.addView(new View(context), new LinearLayout.LayoutParams(0, 1, 1));
            }
            row.addView(
                    button,
                    FairStyle.square(
                            context, button == mPlay ? FairPlayerLayout.TRANSPORT : 48));
        }
        int inset = FairStyle.dp(context, (FairPlayerLayout.TRANSPORT - 38) / 2f);
        mPlay.setPadding(inset, inset, inset, inset);
        return row;
    }

    private int nextRepeatMode() {
        switch (mPlayer.player().getRepeatMode()) {
            case Player.REPEAT_MODE_OFF:
                return Player.REPEAT_MODE_ALL;
            case Player.REPEAT_MODE_ALL:
                return Player.REPEAT_MODE_ONE;
            default:
                return Player.REPEAT_MODE_OFF;
        }
    }

    private View upNext(int bottom) {
        Context context = getContext();
        LinearLayout card = FairStyle.column(context);
        mCard = card;
        GradientDrawable paper = FairStyle.fill(context, R.color.fair_raised, 0);
        float corner = FairStyle.dp(context, 24);
        paper.setCornerRadii(new float[] {corner, corner, corner, corner, 0, 0, 0, 0});
        card.setBackground(paper);
        card.setElevation(FairStyle.dp(context, 8));
        int side = FairStyle.dp(context, FairPlayerLayout.MARGIN);
        card.setPadding(
                side, 0, side, bottom + FairStyle.dp(context, FairPlayerLayout.CARD_BOTTOM));

        View grabber = new View(context);
        grabber.setBackground(FairStyle.fill(context, R.color.fair_line, 3));
        LinearLayout.LayoutParams small =
                new LinearLayout.LayoutParams(
                        FairStyle.dp(context, 36), FairStyle.dp(context, 5));
        small.gravity = Gravity.CENTER_HORIZONTAL;
        small.topMargin = FairStyle.dp(context, FairPlayerLayout.GRABBER - 5);
        card.addView(grabber, small);

        LinearLayout top = FairStyle.row(context);
        TextView heading = FairStyle.heading(context, R.string.fair_player_up_next, 19);
        heading.setGravity(Gravity.CENTER_VERTICAL);
        heading.setBackground(FairStyle.ripple(context, null));
        heading.setOnClickListener(view -> FairQueueSheet.show(context));
        LinearLayout.LayoutParams rest =
                new LinearLayout.LayoutParams(0, FairStyle.match(), 1);
        top.addView(heading, rest);
        FairStyle.capped(mSleepLeft, 12.5f, 1.4f);
        mSleepLeft.setTextColor(context.getColor(R.color.fair_accent));
        top.addView(mSleepLeft);
        mSleep.setOnClickListener(view -> showSleepMenu());
        top.addView(mSleep, FairStyle.square(context, 48));
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ImageButton output =
                    control(R.drawable.fair_ic_output, R.string.fair_output, 24);
            tint(output, R.color.fair_ink_secondary);
            output.setOnClickListener(
                    view -> MediaRouter2.getInstance(context).showSystemOutputSwitcher());
            LinearLayout.LayoutParams last = FairStyle.square(context, 48);
            last.setMarginEnd(-FairStyle.dp(context, 12));
            top.addView(output, last);
        }
        card.addView(
                top,
                new LinearLayout.LayoutParams(
                        FairStyle.match(), FairStyle.dp(context, mSizes.cardHeading)));
        card.addView(
                mUpNext,
                new LinearLayout.LayoutParams(
                        FairStyle.match(), FairStyle.dp(context, mSizes.row * mSizes.rows)));
        return card;
    }

    private TextView time() {
        TextView view = FairStyle.text(getContext(), 12.5f, R.color.fair_ink_secondary);
        view.setTypeface(Typeface.MONOSPACE);
        // The slider says the same.
        view.setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        return view;
    }

    private ImageButton control(@DrawableRes int image, @StringRes int label, int sizeDp) {
        ImageButton button = FairStyle.iconButton(getContext(), image, label, R.color.fair_ink);
        int inset = FairStyle.dp(getContext(), (48 - sizeDp) / 2f);
        button.setPadding(inset, inset, inset, inset);
        return button;
    }

    private static void tint(ImageButton button, int color) {
        button.setImageTintList(
                ColorStateList.valueOf(button.getContext().getColor(color)));
    }

    /** The cover's average colour, fading into the paper from the top. */
    private Drawable washOf(int color) {
        int strong =
                Color.argb(
                        FairStyle.isNight(getContext()) ? WASH_ALPHA_NIGHT : WASH_ALPHA_LIGHT,
                        Color.red(color),
                        Color.green(color),
                        Color.blue(color));
        int clear = Color.argb(0, Color.red(color), Color.green(color), Color.blue(color));
        GradientDrawable wash = new GradientDrawable();
        wash.setGradientType(GradientDrawable.RADIAL_GRADIENT);
        wash.setGradientRadius(FairStyle.dp(getContext(), WASH_RADIUS_DP));
        wash.setGradientCenter(0.5f, 0.05f);
        wash.setColors(new int[] {strong, clear});
        return wash;
    }

    // ---- What it shows ----

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        mPlayer.player().addListener(this);
        mLibrary.addListener(this);
        NetworkChangeNotifier.addConnectionTypeObserver(this);
        refresh();
        follow();
    }

    @Override
    protected void onDetachedFromWindow() {
        removeCallbacks(mFollow);
        mPlayer.player().removeListener(this);
        mLibrary.removeListener(this);
        NetworkChangeNotifier.removeConnectionTypeObserver(this);
        mWash.clear();
        super.onDetachedFromWindow();
    }

    @Override
    public void onEvents(Player player, Player.Events events) {
        refresh();
        follow();
    }

    @Override
    public void onLibraryChanged() {
        refresh();
    }

    @Override
    public void onSongChanged(FairSong song) {
        refresh();
    }

    @Override
    public void onCopyProgress(String id, int percent) {
        showState();
    }

    @Override
    public void onCopyEnded(String id, boolean kept) {
        refresh();
    }

    @Override
    public void onConnectionTypeChanged(int connectionType) {
        refresh();
    }

    private void refresh() {
        FairSong song = mPlayer.song();
        FairQueue queue = mPlayer.queue();
        // The last song was deleted: the screen that shows this one closes it.
        if (song == null || queue == null) return;
        Player player = mPlayer.player();
        boolean isPlaying = mPlayer.wantsToPlay();
        mFrom.setText(queue.title());
        mTitle.setText(song.title);
        mArtist.setText(song.artist == null ? "" : song.artist);
        mCover.show(song);
        mRecord.show(song.title, song.artist, song.cover);
        mRecord.setSpinning(isPlaying);
        mWash.show(song);

        FairStyle.setIcon(
                mPlay,
                isPlaying ? R.drawable.fair_ic_pause : R.drawable.fair_ic_play,
                isPlaying ? R.string.fair_pause : R.string.fair_play);
        boolean canPlay =
                NetworkChangeNotifier.isOnline() || mLibrary.stateOf(song) == KeepState.KEPT;
        enable(mPlay, canPlay || isPlaying);
        enable(mNext, player.hasNextMediaItem());

        FairStyle.setIcon(
                mShuffle,
                R.drawable.fair_ic_shuffle,
                queue.isShuffled() ? R.string.fair_shuffle_on : R.string.fair_shuffle_off);
        tint(mShuffle, queue.isShuffled() ? R.color.fair_accent : R.color.fair_ink_secondary);
        showRepeat(player.getRepeatMode());
        showUpNext(queue.upNext());
        showState();
        showSleep();
        showTime();
    }

    private static void enable(ImageButton button, boolean isEnabled) {
        button.setEnabled(isEnabled);
        button.setAlpha(isEnabled ? 1 : 0.4f);
    }

    private void showRepeat(int mode) {
        int label = R.string.fair_repeat_off;
        if (mode == Player.REPEAT_MODE_ALL) label = R.string.fair_repeat_all;
        if (mode == Player.REPEAT_MODE_ONE) label = R.string.fair_repeat_one;
        FairStyle.setIcon(
                mRepeat,
                mode == Player.REPEAT_MODE_ONE
                        ? R.drawable.fair_ic_repeat_one
                        : R.drawable.fair_ic_repeat,
                label);
        tint(
                mRepeat,
                mode == Player.REPEAT_MODE_OFF ? R.color.fair_ink_secondary : R.color.fair_accent);
    }

    /** Only when the song isn't simply kept; between the times, so nothing makes room for it. */
    private void showState() {
        FairSong song = mPlayer.song();
        if (song == null) return;
        Context context = getContext();
        KeepState state = mLibrary.stateOf(song);
        boolean isOffline = !NetworkChangeNotifier.isOnline();
        boolean canTry = state == KeepState.NOT_KEPT && !isOffline;
        CharSequence words = "";
        if (state != KeepState.KEPT && isOffline) {
            words = context.getString(R.string.fair_row_needs_internet);
        } else if (state == KeepState.KEEPING) {
            words =
                    FairStyle.numbers(
                            context.getString(
                                    R.string.fair_row_keeping,
                                    NumberFormat.getPercentInstance()
                                            .format(mLibrary.percentOf(song.id) / 100.0)));
        } else if (canTry) {
            words = context.getString(R.string.fair_row_failed);
            // Large words of a long language: what to do is enough.
            if (mState.getPaint().measureText(words.toString()) > columnWidth()) {
                words = context.getString(R.string.fair_toast_retry);
            }
        }
        mState.setText(words);
        mState.setTextColor(
                context.getColor(canTry ? R.color.fair_accent : R.color.fair_ink_secondary));
        mState.setClickable(canTry);
        mState.setVisibility(words.length() == 0 ? INVISIBLE : VISIBLE);
        // Long words, or large ones, take the place of the times; the slider says those too.
        float times = 2 * mLeft.getPaint().measureText("\u221200:00 ");
        boolean fits = mState.getPaint().measureText(words.toString()) <= columnWidth() - times;
        mPlayed.setVisibility(fits ? VISIBLE : INVISIBLE);
        mLeft.setVisibility(fits ? VISIBLE : INVISIBLE);
    }

    /** Where the slider and the times are. */
    private int columnWidth() {
        int sides = 2 * FairPlayerLayout.MARGIN;
        if (mSizes.isWide) sides += FairPlayerLayout.MARGIN + mSizes.cover + mSizes.recordShift;
        return mWidth - FairStyle.dp(getContext(), sides);
    }

    private void keepAgain() {
        FairSong song = mPlayer.song();
        if (song != null) mLibrary.keepAgain(song.id, () -> {});
    }

    private void showUpNext(List<String> order) {
        List<String> next = order.subList(0, Math.min(mSizes.rows, order.size()));
        List<String> looks = new ArrayList<>();
        for (String id : next) {
            FairSong song = mLibrary.song(id);
            looks.add(song == null ? id : id + "\n" + song.title + "\n" + song.cover);
        }
        if (looks.equals(mShownNext)) return;
        mShownNext = looks;
        mUpNext.removeAllViews();
        for (String id : next) {
            FairSong song = mLibrary.song(id);
            if (song == null) continue;
            mUpNext.addView(
                    nextRow(song),
                    new LinearLayout.LayoutParams(
                            FairStyle.match(), FairStyle.dp(getContext(), mSizes.row)));
        }
    }

    private View nextRow(FairSong song) {
        Context context = getContext();
        LinearLayout row = FairStyle.row(context);
        row.setBackground(FairStyle.ripple(context, null));
        FairSleeveView cover = new FairSleeveView(context, 40);
        cover.show(song);
        row.addView(cover);
        LinearLayout words = FairStyle.column(context);
        TextView title = FairStyle.oneLine(FairStyle.serifText(context, 16.5f, R.color.fair_ink));
        title.setText(song.title);
        words.addView(title, FairStyle.below(context, 0));
        if (song.artist != null) {
            TextView artist =
                    FairStyle.oneLine(FairStyle.text(context, 13, R.color.fair_ink_secondary));
            artist.setText(song.artist);
            words.addView(artist, FairStyle.below(context, 0));
        }
        LinearLayout.LayoutParams rest = FairStyle.rest();
        rest.setMarginStart(FairStyle.dp(context, 12));
        row.addView(words, rest);
        TextView length = time();
        length.setText(song.length());
        row.addView(length);
        FairStyle.asButton(
                row,
                song.artist == null
                        ? song.title
                        : context.getString(R.string.fair_song_row, song.title, song.artist));
        row.setOnClickListener(view -> mPlayer.playAt(song.id));
        return row;
    }

    // ---- Time ----

    private void follow() {
        removeCallbacks(mFollow);
        showTime();
        showSleep();
        boolean isMoving = mPlayer.player().isPlaying() || mPlayer.sleepsInMs() > 0;
        if (isMoving && isAttachedToWindow()) postDelayed(mFollow, FOLLOW_MS);
    }

    private void showTime() {
        if (mIsSliding) return;
        mSlider.setProgress(Math.round(mPlayer.progress() * SLIDER_STEPS));
        showTime(mPlayer.player().getCurrentPosition());
    }

    private void showTime(long positionMs) {
        long length = mPlayer.lengthMs() / 1000;
        long position = positionMs / 1000;
        setTime(mPlayed, FairSong.time(position));
        setTime(mLeft, length <= 0 ? "" : "\u2212" + FairSong.time(length - position));
        mSlider.setEnabled(length > 0);
        String spoken =
                getContext()
                        .getString(
                                R.string.fair_player_position,
                                FairSong.time(position),
                                FairSong.time(length));
        // A screen reader on the slider hears what the user does to it, not every second.
        if (mIsSliding || !mSlider.isAccessibilityFocused()) {
            ViewCompat.setStateDescription(mSlider, spoken);
        }
    }

    /** It is asked four times a second; the same words again would lay the screen out again. */
    private static void setTime(TextView view, String time) {
        if (!time.contentEquals(view.getText())) view.setText(time);
    }

    private final class Sliding implements SeekBar.OnSeekBarChangeListener {
        @Override
        public void onStartTrackingTouch(SeekBar bar) {
            mIsSliding = true;
        }

        @Override
        public void onProgressChanged(SeekBar bar, int progress, boolean isUser) {
            if (!isUser) return;
            long position = mPlayer.lengthMs() * progress / SLIDER_STEPS;
            // From a keyboard or TalkBack there is no finger to wait for.
            if (!mIsSliding) mPlayer.player().seekTo(position);
            boolean wasSliding = mIsSliding;
            mIsSliding = true;
            showTime(position);
            mIsSliding = wasSliding;
        }

        @Override
        public void onStopTrackingTouch(SeekBar bar) {
            mIsSliding = false;
            mPlayer.player().seekTo(mPlayer.lengthMs() * bar.getProgress() / SLIDER_STEPS);
        }
    }

    // ---- Menus ----

    private void showSleep() {
        long left = mPlayer.sleepsInMs();
        boolean isOn = left > 0 || mPlayer.sleepsAtEndOfSong();
        tint(mSleep, isOn ? R.color.fair_accent : R.color.fair_ink_secondary);
        setTime(mSleepLeft, left > 0 ? FairSong.time((left + 999) / 1000) : "");
    }

    private void showSleepMenu() {
        FairMenu menu = new FairMenu(getContext()).heading(R.string.fair_player_sleep);
        addSleep(menu, R.string.fair_sleep_minutes_10, 10);
        addSleep(menu, R.string.fair_sleep_minutes_20, 20);
        addSleep(menu, R.string.fair_sleep_minutes_30, 30);
        addSleep(menu, R.string.fair_sleep_hour, 60);
        menu.item(
                getContext().getString(R.string.fair_sleep_end_of_song),
                mPlayer.sleepsAtEndOfSong(),
                () -> {
                    mPlayer.sleepAtEndOfSong();
                    follow();
                });
        if (mPlayer.sleepsInMs() > 0 || mPlayer.sleepsAtEndOfSong()) {
            menu.item(
                    R.string.fair_sleep_off,
                    () -> {
                        mPlayer.cancelSleep();
                        follow();
                    });
        }
        menu.showAt(mSleep);
    }

    private void addSleep(FairMenu menu, @StringRes int label, int minutes) {
        menu.item(
                label,
                () -> {
                    mPlayer.sleepAfter(minutes * 60_000L);
                    follow();
                });
    }

    private void showMenu(View button) {
        FairSong song = mPlayer.song();
        if (song == null) return;
        FairMenu menu = new FairMenu(getContext());
        menu.item(R.string.fair_player_speed, () -> showSpeedMenu(button));
        if (mState.isClickable()) menu.item(R.string.fair_toast_retry, this::keepAgain);
        FairSongMenu.addTo(menu, getContext(), song, null);
        menu.showAt(button);
    }

    private void showSpeedMenu(View button) {
        FairMenu menu = new FairMenu(getContext()).heading(R.string.fair_player_speed);
        float now = mPlayer.player().getPlaybackParameters().speed;
        for (float speed : SPEEDS) {
            menu.item(
                    getContext()
                            .getString(
                                    R.string.fair_speed_value,
                                    NumberFormat.getInstance().format(speed)),
                    speed == now,
                    () -> mPlayer.setSpeed(speed));
        }
        menu.showAt(button);
    }
}
