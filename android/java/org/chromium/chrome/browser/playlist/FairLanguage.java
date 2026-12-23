/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;

import org.chromium.chrome.R;
import org.chromium.chrome.browser.language.AppLocaleUtils;
import org.chromium.chrome.browser.language.settings.LanguageItem;
import org.chromium.chrome.browser.language.settings.LanguagesManager;
import org.chromium.chrome.browser.language.settings.LanguagesManager.LanguageListType;
import org.chromium.chrome.browser.lifetime.ApplicationLifetime;
import org.chromium.chrome.browser.profiles.Profile;

import java.util.ArrayList;
import java.util.List;

/** Music Browser: the app's own language, with the languages and the restart Chromium has for it. */
final class FairLanguage {
    /** The one in use, in its own words. */
    static String current(Context context, Profile profile) {
        return name(context, inUse(LanguagesManager.getForProfile(profile)));
    }

    /** The one in use comes first. */
    static void choose(Context context, Profile profile) {
        LanguagesManager manager = LanguagesManager.getForProfile(profile);
        List<LanguageItem> languages = new ArrayList<>();
        languages.add(inUse(manager));
        // All but that one.
        languages.addAll(manager.getPotentialLanguages(LanguageListType.UI_LANGUAGES));
        String[] names = new String[languages.size()];
        for (int i = 0; i < names.length; i++) names[i] = name(context, languages.get(i));
        FairDialogs.choose(
                context,
                R.string.fair_settings_language,
                names,
                /* chosen= */ 0,
                which -> {
                    if (which == 0) return;
                    AppLocaleUtils.setAppLanguagePref(
                            languages.get(which).getCode(),
                            success -> {
                                if (success) ApplicationLifetime.terminate(/* restart= */ true);
                            });
                });
    }

    private static LanguageItem inUse(LanguagesManager manager) {
        LanguageItem language = manager.getLanguageItem(AppLocaleUtils.getAppLanguagePref());
        return language == null ? LanguageItem.makeFollowSystemLanguageItem() : language;
    }

    private static String name(Context context, LanguageItem language) {
        return language.isSystemDefault()
                ? context.getString(R.string.fair_settings_language_default)
                : language.getNativeDisplayName();
    }

    private FairLanguage() {}
}
