/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.util.Locale;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Music Browser: how a saved name is shown, as "title" and "artist" without upload notes. What is
 * saved stays as it was. The iPhone app's rules (FairTitle). Plain Java.
 */
public final class FairTitle {
    private static final String SEPARATOR = " – ";
    private static final String HYPHEN = " - ";
    private static final int ANY_CASE = Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE;

    /** Video-site suffixes that are not part of the song's name. */
    private static final Pattern SUFFIX =
            Pattern.compile(
                    "\\s*[(\\[](official[^)\\]]*|lyrics?[^)\\]]*|lyric video|audio|video|hd|hq"
                            + "|4k[^)\\]]*|visuali[sz]er|remaster(ed)?[^)\\]]*"
                            + "|[^)\\]]*remaster(ed)?)[)\\]]\\s*$",
                    ANY_CASE);

    /** Bracketed upload notes anywhere. "(Live)", "(Acoustic)" and "(feat. …)" stay. */
    private static final Pattern NOTE =
            Pattern.compile(
                    "(\\s+[-–:])?\\s*[(\\[][^()\\[\\]]*\\b(official|lyrics?|lyrical|video|audio|hd"
                            + "|hq|4k|[0-9]+d|visuali[sz]er|remaster(ed)?|mv|clip"
                            + "|full (song|version)|upgrade)\\b[^()\\[\\]]*[)\\]]",
                    ANY_CASE);

    /** Promotion without brackets. A bare "Video" or "Audio" may be the song's name. */
    private static final Pattern TRAILING_NOTE =
            Pattern.compile(
                    "\\s+[-–:]?\\s*((official(\\s+music)?|music|full|lyric(al)?)\\s+"
                            + "(video|audio|mv|m/v)|mv|m/v)\\s*$",
                    ANY_CASE);

    private static final Pattern LEADING_NOTE =
            Pattern.compile(
                    "^\\s*(full\\s+(song|video)|lyrical|lyrics?|official\\s+(video|audio))\\s*:\\s*",
                    ANY_CASE);

    /** A tag needs a letter, so "#1" stays. */
    private static final Pattern HASHTAG = Pattern.compile("(^|\\s)#[\\p{L}_][\\p{L}\\p{N}_]*");

    private static final Pattern VEVO = Pattern.compile("(?<=\\p{L})VEVO$");
    private static final Pattern CAMEL = Pattern.compile("(?<=\\p{Ll})(?=\\p{Lu})");
    private static final Pattern CREDIT_NOTE =
            Pattern.compile("\\s+[(\\[]?Official[)\\]]?$|\\s*[.·]+$", ANY_CASE);

    /** Unicode's emoji that are not music signs, digits, © or ®, as pairs of first and last. */
    private static final int[] EMOJI = {
        0x231A, 0x231B, 0x23CF, 0x23CF, 0x23E9, 0x23F3, 0x23F8, 0x23FA, 0x24C2, 0x24C2, 0x25AA,
        0x25AB, 0x25B6, 0x25B6, 0x25C0, 0x25C0, 0x25FB, 0x25FE, 0x2600, 0x2604, 0x260E, 0x260E,
        0x2611, 0x2611, 0x2614, 0x2615, 0x2618, 0x2618, 0x261D, 0x261D, 0x2620, 0x2620, 0x2622,
        0x2623, 0x2626, 0x2626, 0x262A, 0x262A, 0x262E, 0x262F, 0x2638, 0x263A, 0x2640, 0x2640,
        0x2642, 0x2642, 0x2648, 0x2653, 0x265F, 0x2660, 0x2663, 0x2663, 0x2665, 0x2666, 0x2668,
        0x2668, 0x267B, 0x267B, 0x267E, 0x267F, 0x2692, 0x2697, 0x2699, 0x2699, 0x269B, 0x269C,
        0x26A0, 0x26A1, 0x26A7, 0x26A7, 0x26AA, 0x26AB, 0x26B0, 0x26B1, 0x26BD, 0x26BE, 0x26C4,
        0x26C5, 0x26C8, 0x26C8, 0x26CE, 0x26CF, 0x26D1, 0x26D1, 0x26D3, 0x26D4, 0x26E9, 0x26EA,
        0x26F0, 0x26F5, 0x26F7, 0x26FA, 0x26FD, 0x26FD, 0x2702, 0x2702, 0x2705, 0x2705, 0x2708,
        0x270D, 0x270F, 0x270F, 0x2712, 0x2712, 0x2714, 0x2714, 0x2716, 0x2716, 0x271D, 0x271D,
        0x2721, 0x2721, 0x2728, 0x2728, 0x2733, 0x2734, 0x2744, 0x2744, 0x2747, 0x2747, 0x274C,
        0x274C, 0x274E, 0x274E, 0x2753, 0x2755, 0x2757, 0x2757, 0x2763, 0x2764, 0x2795, 0x2797,
        0x27A1, 0x27A1, 0x27B0, 0x27B0, 0x27BF, 0x27BF, 0x2934, 0x2935, 0x2B05, 0x2B07, 0x2B1B,
        0x2B1C, 0x2B50, 0x2B50, 0x2B55, 0x2B55, 0x3030, 0x3030, 0x303D, 0x303D, 0x3297, 0x3297,
        0x3299, 0x3299, 0x1F000, 0x1FAFF,
    };

    public final String title;

    /** Null when nobody is named. */
    public final String artist;

    private FairTitle(String title, String artist) {
        this.title = title;
        this.artist = artist;
    }

    /** A name that was read before. */
    static FairTitle shown(String title, String artist) {
        return new FairTitle(title, artist);
    }

    /** A song saved by Android has its artist beside its name; the page may have given none. */
    public static FairTitle of(String name, String author) {
        String credit = author == null ? "" : author.trim();
        return split(credit.isEmpty() ? name : name.trim() + SEPARATOR + credit);
    }

    /**
     * The title before the last " – " and the artist after it. Without one, a single " - " is read
     * the video sites' way, artist first, when the part before it has no digits.
     */
    public static FairTitle split(String rawTitle) {
        String text = rawTitle.trim();
        String credit = null;
        // The page's own credit wins over guesses from punctuation.
        int separator = text.lastIndexOf(SEPARATOR);
        if (separator >= 0) {
            String title = text.substring(0, separator).trim();
            String name = text.substring(separator + SEPARATOR.length()).trim();
            if (title.isEmpty() || name.isEmpty()) return new FairTitle(text, null);
            text = title;
            credit = cleanCredit(name);
        }
        if (credit == null) {
            FairTitle legacy = legacySplit(text);
            if (legacy != null) return legacy;
        }
        text = cleanTitle(text);
        for (Matcher suffix = SUFFIX.matcher(text);
                suffix.find() && suffix.start() > 0;
                suffix = SUFFIX.matcher(text)) {
            text = text.substring(0, suffix.start()).trim();
        }
        if (credit != null) return dropRepeatedCredit(credit, text);
        int hyphen = onlyHyphen(text);
        if (hyphen >= 0) {
            String name = text.substring(0, hyphen).trim();
            String title = text.substring(hyphen + HYPHEN.length()).trim();
            if (!name.isEmpty()
                    && !title.isEmpty()
                    && name.codePoints().noneMatch(Character::isDigit)) {
                return new FairTitle(title, name);
            }
        }
        return new FairTitle(text, null);
    }

    /** The place of the only " - ", or -1. */
    private static int onlyHyphen(String text) {
        int first = text.indexOf(HYPHEN);
        return first >= 0 && text.indexOf(HYPHEN, first + HYPHEN.length()) < 0 ? first : -1;
    }

    /** Older saves: "A song (Lyric Video) - Artist". */
    private static FairTitle legacySplit(String text) {
        int hyphen = onlyHyphen(text);
        if (hyphen < 0) return null;
        String song = text.substring(0, hyphen).trim();
        String credit = text.substring(hyphen + HYPHEN.length()).trim();
        Matcher suffix = SUFFIX.matcher(song);
        if (credit.isEmpty() || !suffix.find() || suffix.start() == 0) return null;
        return new FairTitle(song.substring(0, suffix.start()), credit);
    }

    /** Returns the input when nothing would remain. */
    private static String cleanTitle(String title) {
        StringBuilder kept = new StringBuilder();
        title.codePoints().filter(c -> !isDecoration(c)).forEach(kept::appendCodePoint);
        String text = kept.toString().replace('_', ' ');
        text = HASHTAG.matcher(text).replaceAll("");
        // "Song | Film | Singer | Label": the first part is the song.
        int bar = text.indexOf('|');
        if (bar >= 0) {
            String first = text.substring(0, bar).trim();
            if (!first.isEmpty()) text = first;
        }
        text = NOTE.matcher(text).replaceAll("");
        text = TRAILING_NOTE.matcher(text).replaceAll("");
        text = LEADING_NOTE.matcher(text).replaceAll("");
        text = text.replaceAll("\\s+", " ").trim();
        return text.isEmpty() ? title : text;
    }

    /** Emoji, joiners, variation selectors and invisible direction marks. */
    private static boolean isDecoration(int c) {
        for (int i = 0; i < EMOJI.length; i += 2) {
            if (c >= EMOJI[i] && c <= EMOJI[i + 1]) return true;
        }
        return (c >= 0xFE00 && c <= 0xFE0F)
                || (c >= 0xE0100 && c <= 0xE01EF)
                || (c >= 0x200C && c <= 0x200F)
                || (c >= 0x202A && c <= 0x202E)
                || (c >= 0x2066 && c <= 0x2069)
                || c == 0x061C;
    }

    /** "BobMarleyVEVO" is "Bob Marley"; "Rammstein Official" is "Rammstein". */
    private static String cleanCredit(String credit) {
        String text = credit;
        Matcher vevo = VEVO.matcher(text);
        if (vevo.find()) {
            text = CAMEL.matcher(text.substring(0, vevo.start())).replaceAll(" ");
        }
        text = CREDIT_NOTE.matcher(text).replaceAll("").trim();
        return text.isEmpty() ? credit : text;
    }

    private static String lettersOf(String text) {
        StringBuilder letters = new StringBuilder();
        text.toLowerCase(Locale.ROOT)
                .codePoints()
                .filter(Character::isLetterOrDigit)
                .forEach(letters::appendCodePoint);
        return letters.toString();
    }

    /** "Eminem - Without Me" by "Eminem" is "Without Me"; a fuller credit in the title is kept. */
    private static FairTitle dropRepeatedCredit(String credit, String title) {
        if (title.endsWith(SEPARATOR + credit)) {
            return new FairTitle(
                    title.substring(0, title.length() - SEPARATOR.length() - credit.length()),
                    credit);
        }
        String creditLetters = lettersOf(credit);
        int hyphen = onlyHyphen(title);
        if (hyphen >= 0 && !creditLetters.isEmpty()) {
            String artist = title.substring(0, hyphen).trim();
            String song = title.substring(hyphen + HYPHEN.length()).trim();
            boolean isFuller = false;
            for (String joint :
                    new String[] {" &", ",", " and ", " x ", " feat", " ft", " ("}) {
                isFuller |=
                        artist.toLowerCase(Locale.ROOT)
                                .startsWith(credit.toLowerCase(Locale.ROOT) + joint);
            }
            if (!song.isEmpty() && (lettersOf(artist).equals(creditLetters) || isFuller)) {
                return new FairTitle(song, artist);
            }
        }
        return new FairTitle(title, credit);
    }
}
