/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.content.Context;

import org.chromium.base.LocaleUtils;
import org.chromium.chrome.R;
import org.chromium.chrome.browser.language.AppLocaleUtils;
import org.chromium.chrome.browser.language.settings.LanguageItem;
import org.chromium.chrome.browser.language.settings.LanguagesManager;
import org.chromium.chrome.browser.language.settings.LanguagesManager.LanguageListType;
import org.chromium.chrome.browser.lifetime.ApplicationLifetime;
import org.chromium.chrome.browser.profiles.Profile;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/** Music Browser: the app's own language, with the languages and the restart Chromium has for it. */
final class FairLanguage {
    /**
     * The languages our own words are in (res_fair/values-*); Chromium has more. {@code
     * fair_strings.py check} compares the two.
     */
    private static final Set<String> OURS =
            new HashSet<>(
                    Arrays.asList(
                            "ar", "bg", "bs", "ca", "cs", "da", "de", "el", "en", "es", "fi", "fr",
                            "gsw", "he", "hi", "hr", "hu", "id", "it", "ja", "ko", "ms", "nb", "nl",
                            "no", "pl", "pt", "ro", "ru", "sk", "sl", "sr", "sv", "th", "tr", "uk", "vi",
                            "zh"));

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
        for (LanguageItem item : manager.getPotentialLanguages(LanguageListType.UI_LANGUAGES)) {
            if (item.isSystemDefault() || isOurs(item.getCode())) languages.add(item);
        }
        String[] names = new String[languages.size()];
        for (int i = 0; i < names.length; i++) names[i] = name(context, languages.get(i));
        FairDialogs.choose(
                context,
                R.string.fair_settings_language,
                names,
                /* chosen= */ 0,
                which -> {
                    if (which == 0) return;
                    // Else Chromium ends the app at the new language before it can start again.
                    ApplicationLifetime.setRestartForLocaleSwitch(true);
                    AppLocaleUtils.setAppLanguagePref(
                            languages.get(which).getCode(),
                            success -> {
                                if (success) ApplicationLifetime.terminate(/* restart= */ true);
                            });
                });
    }

    /** Serbian is in Cyrillic letters. */
    private static boolean isOurs(String code) {
        return !code.equals("sr-Latn") && OURS.contains(LocaleUtils.toBaseLanguage(code));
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
