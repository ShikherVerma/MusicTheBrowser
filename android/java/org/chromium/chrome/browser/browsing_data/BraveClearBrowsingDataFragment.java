/* Copyright (c) 2024 The Brave Authors. All rights reserved.
 * This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at https://mozilla.org/MPL/2.0/. */

package org.chromium.chrome.browser.browsing_data;

import android.os.Bundle;
import android.view.View;

import androidx.preference.Preference;
import androidx.preference.PreferenceGroupAdapter;
import androidx.preference.PreferenceScreen;

import org.chromium.build.annotations.NonNull;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.settings.BottomInsetViewProvider;
import org.chromium.chrome.browser.settings.BraveSettingsPreferenceGroupAdapter;

/**
 * Music Browser: what a visit to websites leaves behind, and nothing else. Brave's chats and ads, the
 * way to an account's data and the one tab have no place in this app. It never touches Music.
 */
public class BraveClearBrowsingDataFragment extends ClearBrowsingDataFragment
        implements BottomInsetViewProvider {
    @Override
    public View getBottomInsetView(View fragmentView) {
        // The delete button is outside the preference list.
        return fragmentView;
    }

    @Override
    protected @NonNull PreferenceGroupAdapter onCreateAdapter(
            @NonNull PreferenceScreen preferenceScreen) {
        return new BraveSettingsPreferenceGroupAdapter(preferenceScreen);
    }

    /** The settings behind it have another title. */
    @Override
    public void onResume() {
        super.onResume();
        requireActivity().setTitle(R.string.clear_browsing_data_title);
    }

    @Override
    public void onCreatePreferences(Bundle savedInstanceState, String rootKey) {
        super.onCreatePreferences(savedInstanceState, rootKey);

        // Its only entry leads to a help page about another app.
        setHasOptionsMenu(false);
        for (String key :
                new String[] {
                    getPreferenceKey(DialogOption.CLEAR_TABS),
                    PREF_MANAGE_OTHER_GOOGLE_DATA_EXPANDABLE,
                    PREF_SIGN_OUT_OF_CHROME_TEXT
                }) {
            Preference preference = findPreference(key);
            if (preference != null) preference.setVisible(false);
        }
    }
}
