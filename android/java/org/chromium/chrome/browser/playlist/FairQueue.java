/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.Collections;
import java.util.List;
import java.util.Random;

/**
 * Music Browser: the songs that play one after another, in the order they play. The iPhone app's
 * rules (PlayerModel's item queue). A song starts at 0:00; only the song that was open when the app
 * closed goes on where it was. Plain Java.
 */
public final class FairQueue {
    private static final String FORMAT = "1";

    /** What it plays from: a playlist, a mix. */
    private final String mTitle;

    /** As the list was given. */
    private final List<String> mSongs;

    /** As they play. */
    private final List<String> mOrder;

    private String mCurrent;
    private boolean mIsShuffled;
    private int mUnplayableInARow;

    private FairQueue(
            String title, List<String> songs, List<String> order, String current, boolean shuffled) {
        mTitle = title;
        mSongs = new ArrayList<>(songs);
        mOrder = new ArrayList<>(order);
        mCurrent = current;
        mIsShuffled = shuffled;
    }

    /**
     * Starts at {@code start}; without one at the first song, or at any when shuffled. {@code songs}
     * must not be empty.
     */
    public static FairQueue of(
            String title, List<String> songs, String start, boolean shuffled, Random random) {
        String first = start;
        if (first == null) first = songs.get(shuffled ? random.nextInt(songs.size()) : 0);
        FairQueue queue = new FairQueue(title, songs, songs, first, false);
        queue.setShuffled(shuffled, random);
        return queue;
    }

    public String title() {
        return mTitle;
    }

    public List<String> order() {
        return Collections.unmodifiableList(mOrder);
    }

    public String current() {
        return mCurrent;
    }

    public int index() {
        return mOrder.indexOf(mCurrent);
    }

    public boolean isShuffled() {
        return mIsShuffled;
    }

    public List<String> upNext() {
        return Collections.unmodifiableList(mOrder.subList(index() + 1, mOrder.size()));
    }

    /** The song that plays goes on; shuffled, the others follow it in any order. */
    public void setShuffled(boolean shuffled, Random random) {
        mIsShuffled = shuffled;
        mOrder.clear();
        mOrder.addAll(mSongs);
        if (!shuffled) return;
        mOrder.remove(mCurrent);
        Collections.shuffle(mOrder, random);
        mOrder.add(0, mCurrent);
    }

    public void movedTo(String song) {
        if (mOrder.contains(song)) mCurrent = song;
    }

    /**
     * A song was deleted. The one after it becomes the current one, or the one before when it was
     * the last. Returns false when no song is left.
     */
    public boolean remove(String song) {
        int index = mOrder.indexOf(song);
        if (index < 0) return true;
        mOrder.remove(index);
        mSongs.remove(song);
        if (mOrder.isEmpty()) return false;
        if (song.equals(mCurrent)) mCurrent = mOrder.get(Math.min(index, mOrder.size() - 1));
        return true;
    }

    /**
     * The current song has no copy and its stream can't be found. Returns whether to go on to the
     * next one: not after a whole queue of such songs.
     */
    public boolean skipsUnplayable() {
        mUnplayableInARow++;
        if (mUnplayableInARow < mOrder.size()) return true;
        mUnplayableInARow = 0;
        return false;
    }

    public void played() {
        mUnplayableInARow = 0;
    }

    // ---- The song that was open when the app closed ----

    /** Everything but the place in the song, which changes all the time: {@link #savePosition}. */
    public String save() {
        return String.join(
                "\n",
                FORMAT,
                String.valueOf(mIsShuffled),
                mCurrent,
                mTitle.replace('\n', ' '),
                String.join(" ", mSongs),
                mIsShuffled ? String.join(" ", mOrder) : "");
    }

    /** Null when there is nothing to bring back, or that song is no longer in the library. */
    public static FairQueue restore(String saved, Collection<String> library) {
        String[] lines = saved.split("\n", -1);
        if (lines.length != 6 || !FORMAT.equals(lines[0])) return null;
        boolean shuffled = Boolean.parseBoolean(lines[1]);
        List<String> songs = new ArrayList<>(Arrays.asList(lines[4].split(" ")));
        songs.retainAll(library);
        List<String> order = songs;
        if (shuffled) {
            order = new ArrayList<>(Arrays.asList(lines[5].split(" ")));
            order.retainAll(library);
        }
        if (!order.contains(lines[2])) return null;
        return new FairQueue(lines[3], songs, order, lines[2], shuffled);
    }

    public String savePosition(long positionMs) {
        return mCurrent + " " + positionMs;
    }

    /** Where this queue's open song was; 0 when {@code saved} is about another one. */
    public long restorePosition(String saved) {
        if (!saved.startsWith(mCurrent + " ")) return 0;
        try {
            return Math.max(0, Long.parseLong(saved.substring(mCurrent.length() + 1)));
        } catch (NumberFormatException damaged) {
            return 0;
        }
    }
}
