/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * Music Browser: which parts Music shows, from what is in the library and what the user is doing.
 * Never from a size, a scroll position or anything laid out. Plain Java.
 */
public final class FairLibraryLayout {
    public enum Part {
        HEADER,
        EMPTY,
        LATELY,
        MIXES,
        PLAYLISTS_HEADING,
        PLAYLISTS,
        SONGS_HEADING,
        SONGS,
        NOTHING_FOUND,
    }

    public enum Mode {
        LIBRARY,
        PLAYLIST,
        SEARCH,
        EDIT,
    }

    /**
     * {@code songs} counts those of the open list, or the found ones. Before the library was read
     * only its heading shows, so "No songs yet" never flashes up.
     */
    public static List<Part> parts(
            Mode mode, boolean isRead, int songs, int mixes, int playlists) {
        List<Part> parts = new ArrayList<>();
        switch (mode) {
            case LIBRARY:
                parts.add(Part.HEADER);
                if (!isRead) break;
                if (songs == 0) {
                    parts.add(Part.EMPTY);
                } else {
                    parts.add(Part.LATELY);
                    if (mixes > 0) parts.add(Part.MIXES);
                }
                if (playlists > 0) {
                    parts.add(Part.PLAYLISTS_HEADING);
                    parts.add(Part.PLAYLISTS);
                }
                if (songs > 0) {
                    parts.add(Part.SONGS_HEADING);
                    parts.add(Part.SONGS);
                }
                break;
            case PLAYLIST:
                parts.add(Part.HEADER);
                parts.add(Part.SONGS);
                break;
            case SEARCH:
                parts.add(songs == 0 ? Part.NOTHING_FOUND : Part.SONGS);
                break;
            case EDIT:
                parts.add(Part.SONGS);
                break;
        }
        return Collections.unmodifiableList(parts);
    }

    private FairLibraryLayout() {}
}
