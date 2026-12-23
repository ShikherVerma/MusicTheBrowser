/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

/**
 * Music Browser: the printed sleeve of a song without a picture: which paper, which band and which
 * letter. The same on every launch, and as on the iPhone (FairSleeve). Plain Java.
 */
public final class FairSleevePalette {
    /** Sage, sand, blush, mist, straw, lilac: paper and band. */
    private static final int[][] COLOURS = {
        {0xffdfe3dc, 0xff3f6a5f},
        {0xffead8c0, 0xffc4472a},
        {0xffecd9d2, 0xff8c3b3b},
        {0xffd9dfe6, 0xff2f4b6e},
        {0xffefe1b8, 0xff6b5a2a},
        {0xffe1dbe6, 0xff5a4a78},
    };

    public static final int INK = 0xff2b211a;

    static int indexOf(String title) {
        int hash = 0x811c9dc5;
        for (int c : title.codePoints().toArray()) {
            hash = (hash ^ c) * 16_777_619;
        }
        return Integer.remainderUnsigned(hash, COLOURS.length);
    }

    public static int paper(String title) {
        return COLOURS[indexOf(title)][0];
    }

    public static int band(String title) {
        return COLOURS[indexOf(title)][1];
    }

    /** The first letter or digit; empty when there is none. */
    public static String mark(String title) {
        return title.codePoints()
                .filter(Character::isLetterOrDigit)
                .mapToObj(c -> new String(Character.toChars(Character.toUpperCase(c))))
                .findFirst()
                .orElse("");
    }

    private FairSleevePalette() {}
}
