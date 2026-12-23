/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import androidx.annotation.DrawableRes;
import androidx.annotation.StringRes;

import org.chromium.chrome.R;

import java.util.List;

/** Music Browser: our other apps and games on Google Play. Nothing is asked of a server. */
final class FairCatalog {
    static final class Entry {
        final @StringRes int mName;
        final @StringRes int mTagline;

        /** 0 for one whose icon isn't in this app; its printed sleeve stands in. */
        final @DrawableRes int mIcon;

        final String mPackage;

        private Entry(
                @StringRes int name, @StringRes int tagline, @DrawableRes int icon, String slug) {
            mName = name;
            mTagline = tagline;
            mIcon = icon;
            mPackage = "com.shikherverma." + slug;
        }
    }

    private static final Entry REMOTE =
            new Entry(
                    R.string.fair_name_fairremote,
                    R.string.fair_tagline_fairremote,
                    R.drawable.fair_catalog_fairremote,
                    "fairremote");
    private static final Entry ALARM =
            new Entry(
                    R.string.fair_name_fairalarm,
                    R.string.fair_tagline_fairalarm,
                    R.drawable.fair_catalog_fairalarm,
                    "fairalarm");
    private static final Entry TIMER =
            new Entry(
                    R.string.fair_name_fairtimer,
                    R.string.fair_tagline_fairtimer,
                    R.drawable.fair_catalog_fairtimer,
                    "fairtimer");

    /** The ones Settings shows. */
    static final List<Entry> FIRST = List.of(REMOTE, ALARM, TIMER);

    static final List<Entry> APPS =
            List.of(
                    new Entry(
                            R.string.fair_name_fairscanner,
                            R.string.fair_tagline_fairscanner,
                            0,
                            "fairscanner"),
                    new Entry(
                            R.string.fair_name_fairinvoice,
                            R.string.fair_tagline_fairinvoice,
                            0,
                            "fairinvoice"),
                    new Entry(
                            R.string.fair_name_fairmileage,
                            R.string.fair_tagline_fairmileage,
                            0,
                            "fairmileage"),
                    REMOTE,
                    ALARM,
                    new Entry(
                            R.string.fair_name_fairwidgets,
                            R.string.fair_tagline_fairwidgets,
                            0,
                            "fairwidgets"),
                    new Entry(
                            R.string.fair_name_fairpermittest,
                            R.string.fair_tagline_fairpermittest,
                            0,
                            "fairpermittest"),
                    TIMER);

    static final List<Entry> GAMES =
            List.of(
                    new Entry(
                            R.string.fair_name_fairforbidden,
                            R.string.fair_tagline_fairforbidden,
                            0,
                            "fairforbidden"));

    private FairCatalog() {}
}
