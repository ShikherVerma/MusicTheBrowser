/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;

import org.chromium.chrome.browser.ChromeTabbedActivity;
import org.chromium.chrome.browser.app.BraveActivity;
import org.chromium.chrome.browser.profiles.ProfileManager;
import org.chromium.chrome.browser.search_engines.TemplateUrlServiceFactory;
import org.chromium.chrome.browser.tab.Tab;
import org.chromium.components.search_engines.TemplateUrlService;
import org.chromium.content_public.browser.LoadUrlParams;
import org.chromium.content_public.browser.WebContents;
import org.chromium.url.GURL;

/** Music Browser: opens addresses and searches in the one tab. */
public final class FairPages {
    /** Our page of openly licensed songs. {@code PlaylistTabHelper} lets it start by itself. */
    private static final String SAMPLE_PAGE =
            "https://shikherverma.com/fairapps/fairmusicbrowser/listen/";

    /** Plays the page's first song; its player may get it a moment later. */
    private static final String PLAY =
            "(async () => { for (let i = 0; i < 60; i++) {"
                    + " const media = document.querySelector('audio, video');"
                    + " if (media) { await media.play().catch(() => {}); return; }"
                    + " await new Promise(resolve => setTimeout(resolve, 250)); } })()";

    private static boolean sPlaysSample;

    /** Without a tab, when only Music was opened from its notification, Browse starts with it. */
    public static void open(Context context, String address) {
        sPlaysSample = false;
        Tab tab = tab();
        if (tab != null) {
            tab.loadUrl(new LoadUrlParams(address));
            return;
        }
        Intent browse = new Intent(Intent.ACTION_VIEW, Uri.parse(address));
        browse.setPackage(context.getPackageName());
        browse.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(browse);
    }

    /** Searches the web with the search engine of the address field. */
    public static void search(Context context, String words) {
        TemplateUrlService engines =
                TemplateUrlServiceFactory.getForProfile(ProfileManager.getLastUsedRegularProfile());
        engines.runWhenLoaded(
                () -> {
                    String address = engines.getUrlForSearchQuery(words);
                    if (address != null && !address.isEmpty()) open(context, address);
                });
    }

    static boolean isSearch(GURL address) {
        return TemplateUrlServiceFactory.getForProfile(ProfileManager.getLastUsedRegularProfile())
                .isSearchResultsPageFromDefaultSearchProvider(address);
    }

    /** Opens the sample page and plays its first song. */
    public static void playSample(Context context) {
        open(context, SAMPLE_PAGE);
        sPlaysSample = true;
    }

    static void onPageLoaded(Tab tab) {
        if (!sPlaysSample || !tab.getUrl().getSpec().equals(SAMPLE_PAGE)) return;
        sPlaysSample = false;
        WebContents page = tab.getWebContents();
        if (page != null) page.evaluateJavaScript(PLAY, null);
    }

    /** Closes what is open over Browse. */
    static void showBrowse(Activity from) {
        Intent browse = new Intent(from, ChromeTabbedActivity.class);
        browse.setAction(Intent.ACTION_VIEW);
        browse.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        from.startActivity(browse);
    }

    /** Puts the cursor in the address field. */
    static void focusAddress() {
        try {
            BraveActivity.getBraveActivity().focusFairAddress();
        } catch (BraveActivity.BraveActivityNotFoundException noBrowse) {
            // Nothing to type in.
        }
    }

    private static Tab tab() {
        try {
            return BraveActivity.getBraveActivity().getActivityTab();
        } catch (BraveActivity.BraveActivityNotFoundException noBrowse) {
            return null;
        }
    }

    private FairPages() {}
}
