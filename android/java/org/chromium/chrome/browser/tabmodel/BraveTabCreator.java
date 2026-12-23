/* Copyright (c) 2020 The Brave Authors. All rights reserved.
 * This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this file,
 * You can obtain one at https://mozilla.org/MPL/2.0/. */

package org.chromium.chrome.browser.tabmodel;

import android.app.Activity;
import android.content.Intent;

import org.chromium.base.supplier.OneshotSupplier;
import org.chromium.build.annotations.Nullable;
import org.chromium.chrome.browser.IntentHandler;
import org.chromium.chrome.browser.compositor.CompositorViewHolder;
import org.chromium.chrome.browser.profiles.ProfileProvider;
import org.chromium.chrome.browser.tab.RedirectHandlerTabHelper;
import org.chromium.chrome.browser.tab.Tab;
import org.chromium.chrome.browser.tab.TabDelegateFactory;
import org.chromium.chrome.browser.tab.TabLaunchType;
import org.chromium.chrome.browser.tab.TabLaunchTypeUtils;
import org.chromium.components.embedder_support.util.UrlUtilities;
import org.chromium.content_public.browser.LoadUrlParams;
import org.chromium.ui.base.WindowAndroid;
import org.chromium.url.GURL;

import java.util.ArrayList;
import java.util.List;
import java.util.function.Supplier;

public class BraveTabCreator extends ChromeTabCreator {
    private final boolean mIsPrivate;
    private final Supplier<TabModelSelector> mFairSelectorSupplier;

    public BraveTabCreator(
            Activity activity,
            WindowAndroid nativeWindow,
            Supplier<TabDelegateFactory> tabDelegateFactory,
            OneshotSupplier<ProfileProvider> profileProviderSupplier,
            boolean incognito,
            AsyncTabParamsManager asyncTabParamsManager,
            Supplier<TabModelSelector> tabModelSelectorSupplier,
            Supplier<CompositorViewHolder> compositorViewHolderSupplier) {
        super(
                activity,
                nativeWindow,
                tabDelegateFactory,
                profileProviderSupplier,
                incognito,
                asyncTabParamsManager,
                tabModelSelectorSupplier,
                compositorViewHolderSupplier);
        mIsPrivate = incognito;
        mFairSelectorSupplier = tabModelSelectorSupplier;
    }

    /**
     * Music Browser: one tab. What would open another loads in it: links, other apps, Home. Only
     * the first tab, tabs that come back at a start (the others are closed then), and tabs that move
     * here with their page are made as usual.
     */
    @Override
    @Nullable Tab createNewTab(
            LoadUrlParams loadUrlParams,
            @Nullable String title,
            @TabLaunchType int type,
            @Nullable Tab parent,
            int position,
            @Nullable Intent intent,
            boolean copyHistory) {
        Tab tab = mIsPrivate ? null : currentTab();
        if (tab == null
                || copyHistory
                || type == TabLaunchType.FROM_RESTORE
                || type == TabLaunchType.FROM_SYNC_BACKGROUND
                || type == TabLaunchType.FROM_SPECULATIVE_BACKGROUND_CREATION
                || TabLaunchTypeUtils.isReparentingLaunch(type)
                || IntentHandler.getTabId(intent) != Tab.INVALID_TAB_ID) {
            return super.createNewTab(
                    loadUrlParams, title, type, parent, position, intent, copyHistory);
        }
        RedirectHandlerTabHelper.updateIntentInTab(tab, intent, tab.isCustomTab());
        tab.loadUrl(loadUrlParams);
        return tab;
    }

    private @Nullable Tab currentTab() {
        TabModelSelector selector = mFairSelectorSupplier.get();
        Tab tab = selector == null ? null : selector.getCurrentTab();
        return tab == null || tab.isIncognito() || tab.isClosing() || tab.isDestroyed()
                ? null
                : tab;
    }

    /** A page's window.open(): returns whether {@code address} loads in the page's tab instead. */
    public static boolean opensInTab(Tab tab, GURL address) {
        if (tab.isIncognito() || !UrlUtilities.isHttpOrHttps(address)) return false;
        tab.loadUrl(new LoadUrlParams(address));
        return true;
    }

    /** Tabs of the first version, and the one behind a link from another app: nothing shows them. */
    public static void closeOtherTabs(TabModelSelector selector) {
        TabModel tabs = selector.getModel(/* incognito= */ false);
        Tab shown = tabs.getTabAt(tabs.index());
        if (shown == null) return;
        List<Tab> others = new ArrayList<>();
        for (int i = 0; i < tabs.getCount(); i++) {
            Tab tab = tabs.getTabAt(i);
            if (tab != null && tab != shown) others.add(tab);
        }
        if (others.isEmpty()) return;
        tabs.getTabRemover()
                .forceCloseTabs(TabClosureParams.closeTabs(others).allowUndo(false).build());
    }
}
