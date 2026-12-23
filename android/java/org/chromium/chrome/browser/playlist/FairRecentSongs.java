/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import org.chromium.chrome.browser.preferences.ChromeSharedPreferences;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Music Browser: the songs in the order they were kept, newest first, and when. The first version
 * stored the order only, so its songs have no date and none is made up.
 */
final class FairRecentSongs {
    private static final String KEY = "fair.recent_song_ids";
    private static final String TIMES_KEY = "fair.kept_times";

    static List<String> read() {
        Set<String> ids = new LinkedHashSet<>();
        try {
            JSONArray stored =
                    new JSONArray(ChromeSharedPreferences.getInstance().readString(KEY, "[]"));
            for (int i = 0; i < stored.length(); i++) {
                String id = stored.getString(i);
                if (!id.isEmpty()) ids.add(id);
            }
        } catch (JSONException damaged) {
            // The songs are all there; only their order is lost.
        }
        return new ArrayList<>(ids);
    }

    static Map<String, Instant> readTimes() {
        Map<String, Instant> times = new HashMap<>();
        JSONObject stored = storedTimes();
        for (Iterator<String> ids = stored.keys(); ids.hasNext(); ) {
            String id = ids.next();
            long time = stored.optLong(id);
            if (time > 0) times.put(id, Instant.ofEpochMilli(time));
        }
        return times;
    }

    private static JSONObject storedTimes() {
        try {
            return new JSONObject(
                    ChromeSharedPreferences.getInstance().readString(TIMES_KEY, "{}"));
        } catch (JSONException damaged) {
            return new JSONObject();
        }
    }

    static void record(String id) {
        List<String> ids = read();
        ids.remove(id);
        ids.add(0, id);
        ChromeSharedPreferences.getInstance().writeString(KEY, new JSONArray(ids).toString());
        JSONObject times = storedTimes();
        try {
            times.put(id, System.currentTimeMillis());
        } catch (JSONException impossible) {
            return;
        }
        ChromeSharedPreferences.getInstance().writeString(TIMES_KEY, times.toString());
    }

    static void forget(String id) {
        List<String> ids = read();
        if (!ids.remove(id)) return;
        ChromeSharedPreferences.getInstance().writeString(KEY, new JSONArray(ids).toString());
        JSONObject times = storedTimes();
        times.remove(id);
        ChromeSharedPreferences.getInstance().writeString(TIMES_KEY, times.toString());
    }

    private FairRecentSongs() {}
}
