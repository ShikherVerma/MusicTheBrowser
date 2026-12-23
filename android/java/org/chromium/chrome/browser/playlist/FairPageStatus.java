/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.net.URI;
import java.net.URISyntaxException;
import java.util.HashSet;
import java.util.Set;

/**
 * Music Browser: what the address field says about the page's song, and which news is worth a
 * message. The iPhone app's rules (FairBrowseController). Plain Java.
 */
public final class FairPageStatus {
    public enum Sign {
        NONE,
        KEEPING,
        KEPT,
        NOT_KEPT,
    }

    /** Why a song that was heard isn't kept. */
    public enum Reason {
        /** The site protects it. */
        PROTECTED,
        UNKNOWN,
        /** The free songs are used up. */
        LIMIT,
        /** Its copy failed; it can be tried again. */
        FAILED,
    }

    /** The address the sign is about. */
    private String mPage = "";

    private Sign mSign = Sign.NONE;
    private Reason mReason;

    /** The library's song; null when it has none. */
    private String mSongId;

    private final Set<String> mToldPages = new HashSet<>();
    private final Set<String> mToldSites = new HashSet<>();
    private boolean mToldLimit;

    public Sign sign() {
        return mSign;
    }

    /** Null unless the sign is {@link Sign#NOT_KEPT}. */
    public Reason reason() {
        return mReason;
    }

    public String songId() {
        return mSongId;
    }

    /** The tab shows {@code address}. A part of the same page keeps its sign. */
    public void showsPage(String address) {
        String page = FairKeepGate.songPage(address);
        if (page.equals(mPage)) return;
        mPage = page;
        clear();
    }

    /** Whether the sign is about {@code address}: a file can be looked up longer than a page shows. */
    public boolean isOn(String address) {
        return FairKeepGate.songPage(address).equals(mPage);
    }

    /** The page plays something the library doesn't know. */
    public void clear() {
        set(Sign.NONE, null, null);
    }

    public void keeping(String songId) {
        set(Sign.KEEPING, null, songId);
    }

    public void kept(String songId) {
        set(Sign.KEPT, null, songId);
    }

    /** A song's copy ended: only the page that shows this song says so. */
    public void copyEnded(String songId, boolean kept) {
        if (!songId.equals(mSongId)) return;
        set(kept ? Sign.KEPT : Sign.NOT_KEPT, kept ? null : Reason.FAILED, songId);
    }

    public void deleted(String songId) {
        if (songId.equals(mSongId)) clear();
    }

    /**
     * Returns whether to say so now as well: the protected stream once per site, the free songs once,
     * an unknown reason once per page, a failed copy always.
     */
    public boolean notKept(Reason reason, String songId) {
        set(Sign.NOT_KEPT, reason, songId);
        switch (reason) {
            case PROTECTED:
                return mToldPages.add(mPage) && mToldSites.add(siteOf(mPage));
            case UNKNOWN:
                return mToldPages.add(mPage);
            case LIMIT:
                boolean told = mToldLimit;
                mToldLimit = true;
                return !told;
            case FAILED:
                return true;
        }
        return false;
    }

    private void set(Sign sign, Reason reason, String songId) {
        mSign = sign;
        mReason = reason;
        mSongId = songId;
    }

    private static String siteOf(String page) {
        try {
            String host = new URI(page).getHost();
            return host == null ? page : host;
        } catch (URISyntaxException notAnAddress) {
            return page;
        }
    }
}
