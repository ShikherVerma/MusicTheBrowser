/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.text.Normalizer;
import java.time.Instant;
import java.util.Locale;

/** Music Browser: a song of the library, as the screens and the player use it. Plain Java. */
public final class FairSong {
    private static final double MICROSECONDS = 1_000_000;

    public final String id;

    /** As the library has it. */
    public final String name;

    public final String author;

    /** As it is shown ({@link FairTitle}). */
    public final String title;

    /** Null when nobody is named. */
    public final String artist;

    /** 0 when unknown. */
    public final double seconds;

    /** The page it was heard on. */
    public final String page;

    /** The page or the frame in it that asked for the media. */
    public final String mediaPage;

    /** The media's own address. */
    public final String media;

    /** Its file on the phone; empty while there is none. */
    public final String copy;

    /** Music Browser 1.0 saved only the list of its parts (HLS), not the parts. */
    public final boolean hasOnlyList;

    /** Its picture: a file, or an address until that is there; may be empty. */
    public final String cover;

    /** Null when it was kept before dates were stored. */
    public final Instant keptAt;

    private FairSong(Builder from, FairTitle shown) {
        id = from.id;
        name = from.name;
        author = from.author;
        title = shown.title;
        artist = shown.artist;
        seconds = from.seconds;
        page = from.page;
        mediaPage = from.mediaPage;
        media = from.media;
        copy = from.copy;
        hasOnlyList = from.hasOnlyList;
        cover = from.cover;
        keptAt = from.keptAt;
    }

    public boolean hasCopy() {
        return !copy.isEmpty();
    }

    /** What plays it: the copy, or the web until that is there. */
    public String source() {
        return hasCopy() ? copy : media;
    }

    /** Whether each word of {@code query} is in its title or its artist, accents aside. */
    public boolean matches(String query) {
        String words = plain(query).trim();
        if (words.isEmpty()) return true;
        String named = plain(artist == null ? title : title + " " + artist);
        for (String word : words.split("\\s+")) {
            if (!named.contains(word)) return false;
        }
        return true;
    }

    private static String plain(String text) {
        return Normalizer.normalize(text, Normalizer.Form.NFD)
                .replaceAll("\\p{M}+", "")
                .toLowerCase(Locale.ROOT);
    }

    /** "3:25", or empty when the length isn't known. */
    public String length() {
        return length((long) seconds);
    }

    public static String length(long seconds) {
        if (seconds <= 0) return "";
        return time(seconds);
    }

    /** "0:00", "3:25", "1:02:03". */
    public static String time(long seconds) {
        long s = Math.max(0, seconds);
        return s < 3600
                ? String.format(Locale.getDefault(), "%d:%02d", s / 60, s % 60)
                : String.format(Locale.getDefault(), "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60);
    }

    /** The library stores lengths as microseconds in text. */
    public static double secondsOf(String microseconds) {
        try {
            long value = Long.parseLong(microseconds);
            // The largest value stands for "endless".
            return value > 0 && value != Long.MAX_VALUE ? value / MICROSECONDS : 0;
        } catch (NumberFormatException unknown) {
            return 0;
        }
    }

    public static final class Builder {
        private final String id;
        private final String name;
        private final String author;
        private double seconds;
        private String page = "";
        private String mediaPage = "";
        private String media = "";
        private String copy = "";
        private boolean hasOnlyList;
        private String cover = "";
        private Instant keptAt;

        public Builder(String id, String name, String author) {
            this.id = id;
            this.name = name;
            this.author = author == null ? "" : author;
        }

        public Builder heardOn(String page, String mediaPage, String media, double seconds) {
            this.page = page;
            this.mediaPage = mediaPage.isEmpty() ? page : mediaPage;
            this.media = media;
            this.seconds = seconds;
            return this;
        }

        /**
         * @param cached whether the library has a file at {@code file}
         * @param joined the file Brave's service joined from a stream's parts; mostly empty
         */
        public Builder file(boolean cached, String file, String joined) {
            // A copy made of parts has its own list beside them (fair_stream_saver.h).
            boolean isList = file.endsWith(".m3u8") && !file.endsWith("/song.m3u8");
            copy = !joined.isEmpty() ? joined : cached && !isList ? file : "";
            hasOnlyList = cached && isList && joined.isEmpty();
            return this;
        }

        public Builder cover(String cover) {
            this.cover = cover;
            return this;
        }

        public Builder keptAt(Instant keptAt) {
            this.keptAt = keptAt;
            return this;
        }

        /** {@code before}, the same song as last read, saves reading its name again. */
        public FairSong build(FairSong before) {
            boolean isNamed =
                    before != null && before.name.equals(name) && before.author.equals(author);
            return new FairSong(
                    this,
                    isNamed
                            ? FairTitle.shown(before.title, before.artist)
                            : FairTitle.of(name, author));
        }
    }
}
