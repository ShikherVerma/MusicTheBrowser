/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

/**
 * Music Browser: the mixes the library makes from its own songs: an artist's, songs kept after dark
 * (9 pm to 5 am) and songs kept this week. The iPhone app's rules (FairMix). Plain Java.
 */
public final class FairMixes {
    private static final int MINIMUM_SONGS = 3;
    private static final int MAXIMUM_ARTISTS = 2;

    public enum Kind {
        ARTIST,
        AFTER_DARK,
        THIS_WEEK,
    }

    public static final class Song {
        final String mId;
        final String mArtist;
        final Instant mKeptAt;

        /** {@code artist} as {@link FairTitle} names it; {@code keptAt} null when not known. */
        public Song(String id, String artist, Instant keptAt) {
            mId = id;
            mArtist = artist;
            mKeptAt = keptAt;
        }
    }

    public static final class Mix {
        public final Kind kind;

        /** Null for the mixes of a time. */
        public final String artist;

        public final List<String> songIds;

        private Mix(Kind kind, String artist, List<String> songIds) {
            this.kind = kind;
            this.artist = artist;
            this.songIds = songIds;
        }
    }

    /**
     * {@code songs} newest first, as the mixes are. A time mix that would hold the whole library
     * says nothing new, so it is left out.
     */
    public static List<Mix> from(List<Song> songs, Instant now, ZoneId zone) {
        // In the order of the newest song.
        Map<String, Mix> artists = new LinkedHashMap<>();
        List<String> afterDark = new ArrayList<>();
        List<String> thisWeek = new ArrayList<>();
        Instant weekAgo = now.minus(Duration.ofDays(7));
        for (Song song : songs) {
            if (song.mArtist != null && !isLabel(song.mArtist)) {
                artists.computeIfAbsent(
                                song.mArtist.toLowerCase(Locale.ROOT),
                                key -> new Mix(Kind.ARTIST, song.mArtist, new ArrayList<>()))
                        .songIds
                        .add(song.mId);
            }
            if (song.mKeptAt == null) continue;
            int hour = song.mKeptAt.atZone(zone).getHour();
            if (hour >= 21 || hour < 5) afterDark.add(song.mId);
            if (song.mKeptAt.isAfter(weekAgo)) thisWeek.add(song.mId);
        }

        List<Mix> byArtist = new ArrayList<>(artists.values());
        byArtist.removeIf(mix -> mix.songIds.size() < MINIMUM_SONGS);
        // A stable sort: of two artists with as many songs, the one kept last comes first.
        byArtist.sort((a, b) -> Integer.compare(b.songIds.size(), a.songIds.size()));
        List<Mix> mixes =
                new ArrayList<>(
                        byArtist.subList(0, Math.min(MAXIMUM_ARTISTS, byArtist.size())));
        if (isWorthAMix(afterDark, songs)) mixes.add(new Mix(Kind.AFTER_DARK, null, afterDark));
        if (isWorthAMix(thisWeek, songs)) mixes.add(new Mix(Kind.THIS_WEEK, null, thisWeek));
        return mixes;
    }

    private static boolean isWorthAMix(List<String> ids, List<Song> songs) {
        return ids.size() >= MINIMUM_SONGS && ids.size() < songs.size();
    }

    /** Label and show channels upload many artists' songs, so their name makes no artist mix. */
    private static final Set<String> LABELS =
            new HashSet<>(
                    Arrays.asList(
                            "t-series",
                            "zee music company",
                            "sony music india",
                            "saregama music",
                            "tips official",
                            "yrf",
                            "speed records",
                            "desi music factory",
                            "eros now music",
                            "shemaroo filmi gaane",
                            "coke studio",
                            "coke studio pakistan",
                            "coke studio bharat",
                            "mtv unplugged",
                            "scoopwhoop",
                            "hybe labels",
                            "smtown",
                            "1thek (원더케이)",
                            "jyp entertainment",
                            "nocopyrightsounds",
                            "trap nation",
                            "chill nation",
                            "proximity",
                            "majestic casual",
                            "mrsuicidesheep"));

    private static boolean isLabel(String name) {
        String key = name.toLowerCase(Locale.ROOT);
        return LABELS.contains(key)
                || key.endsWith(" records")
                || key.endsWith(" labels")
                || key.endsWith(" music company")
                || key.endsWith(" entertainment");
    }

    private FairMixes() {}
}
