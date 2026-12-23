/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.net.URI;
import java.net.URISyntaxException;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Music Browser: what happens to a song that a page played. Plain Java, so its rules are tested
 * without a phone; they are the iPhone app's (PlaylistAutoAddGate, PlaylistTabHelper). The page
 * reporter has already counted the seconds that song itself was heard, outside any ad.
 */
public final class FairKeepGate {
    /** Heard this long, a song is kept. */
    public static final double HEARD_SECONDS = 10;

    /** Two lengths of one song, as two players round them. */
    private static final double SAME_LENGTH_SECONDS = 2;

    public enum Decision {
        /** Not heard long enough, or not heard at all. */
        IGNORE,
        KEEP,
        ALREADY_KEPT,
        /** Protected, endless, or without an address a copy could be made from. */
        CANT_KEEP,
    }

    /** A song: one that was heard, or one in the library. */
    public static final class Song {
        /** The library's own; null for a song that was heard. */
        public final String id;

        /** The page it was heard on, or the address that stands for it. */
        public final String page;

        /** The media's own address; empty when only its page is known. */
        public final String media;

        /** 0 when unknown. */
        public final double seconds;

        public Song(String page, String media, double seconds) {
            this(null, page, media, seconds);
        }

        public Song(String id, String page, String media, double seconds) {
            this.id = id;
            this.page = page == null ? "" : page;
            this.media = media == null ? "" : media;
            this.seconds = seconds;
        }
    }

    public static Decision decide(
            Song heard,
            boolean isPageResolved,
            boolean isAudible,
            boolean isProtected,
            boolean isEndless,
            double heardSeconds,
            Iterable<Song> library) {
        if (!isAudible || heardSeconds < HEARD_SECONDS) return Decision.IGNORE;
        if (find(heard, isPageResolved, library) != null) return Decision.ALREADY_KEPT;
        String source = isPageResolved ? heard.page : heard.media;
        if (isProtected || isEndless || !source.startsWith("https://")) return Decision.CANT_KEEP;
        return Decision.KEEP;
    }

    /** The library's copy of a song; null when it has none. */
    public static Song find(Song heard, boolean isPageResolved, Iterable<Song> library) {
        for (Song kept : library) {
            if (isSameSong(heard, isPageResolved, kept)) return kept;
        }
        return null;
    }

    /**
     * One page can play many songs, so a page stands for its song only when the media has no
     * address of its own, and then only while the length is the same. Otherwise the media's address
     * tells songs apart, except that a signed one is new at every visit: the same file on the same
     * page is the same song, unless its length says otherwise.
     */
    static boolean isSameSong(Song heard, boolean isPageResolved, Song kept) {
        boolean samePage = songPage(heard.page).equals(songPage(kept.page));
        if (isWatchPage(heard.page)) return samePage;
        if (isPageItself(kept)) return samePage;
        if (isPageResolved) return samePage && canBeAsLong(heard, kept);
        if (heard.media.isEmpty()) return false;
        if (heard.media.equals(kept.media)) return true;
        return samePage
                && withoutQuery(heard.media).equals(withoutQuery(kept.media))
                && canBeAsLong(heard, kept);
    }

    /**
     * On some sites the first version saved the web page in place of its song. Such an entry stands
     * for the first song that is heard there. A file opened by its own address looks the same.
     */
    static boolean isPageItself(Song kept) {
        return !kept.media.isEmpty() && kept.media.equals(kept.page);
    }

    /** Whether {@code heard} is what {@code kept} should have been. */
    static boolean repairs(Song heard, boolean isPageResolved, Song kept) {
        return !isPageResolved && isPageItself(kept) && !heard.media.equals(kept.media);
    }

    /**
     * Whether a kept song has the name of another one: a page that still showed the song before gave
     * it. Songs heard under their own name later get that. Two songs can have one name, so it has to
     * be {@code heardName} that is another.
     */
    static boolean isMisnamed(
            Song heard,
            String heardName,
            Song kept,
            String keptName,
            Iterable<String> namesOfOthers) {
        if (heardName.isEmpty() || heardName.equals(keptName) || !canBeAsLong(heard, kept)) {
            return false;
        }
        for (String name : namesOfOthers) {
            if (name.equals(keptName)) return true;
        }
        return false;
    }

    private static boolean canBeAsLong(Song a, Song b) {
        return a.seconds <= 0
                || b.seconds <= 0
                || Math.abs(a.seconds - b.seconds) <= SAME_LENGTH_SECONDS;
    }

    private static final Pattern VIDEO_ID = Pattern.compile("(?:^|&)v=([\\w-]{11})(?:&|$)");

    /**
     * The address that stands for the song of a page: a watch page without its host and mix, any
     * other page without the part after "#".
     */
    public static String songPage(String address) {
        int fragment = address.indexOf('#');
        String page = fragment < 0 ? address : address.substring(0, fragment);
        try {
            URI uri = new URI(page);
            String host = uri.getHost();
            if (host != null
                    && host.matches("(?:(?:www|m|music)\\.)?youtube\\.com")
                    && "/watch".equals(uri.getPath())
                    && uri.getRawQuery() != null) {
                Matcher id = VIDEO_ID.matcher(uri.getRawQuery());
                if (id.find()) return "https://m.youtube.com/watch?v=" + id.group(1);
            }
        } catch (URISyntaxException notAnAddress) {
            // Compared as it is.
        }
        return page;
    }

    private static boolean isWatchPage(String address) {
        return songPage(address).startsWith("https://m.youtube.com/watch?v=");
    }

    private static String withoutQuery(String address) {
        int query = address.indexOf('?');
        return query < 0 ? address : address.substring(0, query);
    }

    private FairKeepGate() {}
}
