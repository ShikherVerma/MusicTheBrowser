/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

/**
 * Music Browser: the sizes of Now Playing, in dp. They come from the window and the text size only,
 * never from the song, the queue or anything laid out, so the cover and the buttons stay where they
 * are from song to song. The iPhone app's rules (FairNowPlayingLayout). Plain Java.
 */
public final class FairPlayerLayout {
    public static final int MARGIN = 24;
    public static final int TOP_BAR = 52;
    public static final int COVER_TOP = 10;
    public static final int TITLE_TOP = 20;
    public static final int SCRUBBER_TOP = 12;
    public static final int TRANSPORT = 76;
    public static final int TRANSPORT_TOP = 12;
    public static final int CARD_TOP = 16;
    public static final int GRABBER = 11;
    public static final int CARD_BOTTOM = 8;

    /** The record behind the cover, as a share of it. */
    public static final float RECORD = 0.95f;

    private static final int MINIMUM_COVER = 160;
    private static final int MAXIMUM_ROWS = 3;

    /** How far the record sits right of the cover's edge, as a share of the cover. */
    private static final float RECORD_SHIFT = 0.17f;

    private static final int RECORD_EDGE = 8;

    /** Titles grow to this and no further. */
    private static final float MAXIMUM_TITLE_SCALE = 1.4f;

    /** Cover beside the controls instead of above them. */
    public final boolean isWide;

    public final int cover;

    /** From the cover's leading edge to the record's. */
    public final int recordShift;

    /** Two lines of title and one of artist, however long the song's own are. */
    public final int titleBlock;

    /** The slider and its times. */
    public final int scrubber;

    /** "Up next" and its two buttons. */
    public final int cardHeading;

    public final int row;

    /** Songs of Up next; a shorter queue leaves some empty. */
    public final int rows;

    /** {@code width} and {@code height} of the window without the system's bars. */
    public FairPlayerLayout(float width, float height, float textScale) {
        float title = Math.min(textScale, MAXIMUM_TITLE_SCALE);
        titleBlock = Math.round(2 * 37 * title + 3 + 23 * textScale);
        scrubber = Math.round(32 + 17 * textScale);
        cardHeading = Math.round(Math.max(48, 26 * textScale));
        row = Math.round(Math.max(40, 38 * textScale) + 13);
        isWide = width > height;

        float below = heightWithoutRows();
        if (isWide) {
            rows = MAXIMUM_ROWS;
            float room = Math.min(height - TOP_BAR - 2 * COVER_TOP, width * 0.4f - MARGIN);
            cover = Math.round(Math.max(MINIMUM_COVER, room));
            recordShift = Math.round(cover * RECORD_SHIFT);
            return;
        }
        float full = (width - 2 * MARGIN) * 0.857f;
        float room = height - TOP_BAR - COVER_TOP - below;
        rows = Math.min(MAXIMUM_ROWS, Math.max(1, (int) Math.floor((room - full) / row)));
        float side = Math.min(full, Math.max(MINIMUM_COVER, room - rows * row));
        cover = Math.round(side);
        // Centred, the cover leaves this much on its right for the record.
        float right = (width - side) / 2 - RECORD_EDGE;
        recordShift =
                Math.round(
                        Math.max(0, Math.min(side * RECORD_SHIFT, side * (1 - RECORD) + right)));
    }

    /** Everything under the cover but Up next's songs. */
    public int heightWithoutRows() {
        return TITLE_TOP
                + titleBlock
                + SCRUBBER_TOP
                + scrubber
                + TRANSPORT_TOP
                + TRANSPORT
                + CARD_TOP
                + GRABBER
                + cardHeading
                + CARD_BOTTOM;
    }
}
