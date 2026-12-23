/* Copyright 2026 The Music Browser Authors. MPL-2.0. */
package org.chromium.chrome.browser.playlist;

import org.chromium.chrome.browser.preferences.website.BraveShieldsContentSettings;
import org.chromium.chrome.browser.profiles.Profile;
import org.chromium.components.browser_ui.site_settings.ContentSettingException;
import org.chromium.components.browser_ui.site_settings.WebsitePreferenceBridge;
import org.chromium.components.content_settings.ContentSetting;
import org.chromium.components.content_settings.ContentSettingsType;

/** Music Browser: "Block ads", on every website or on none. The page filter follows it. */
final class FairAdBlocking {
    private static final String EVERYWHERE = "*";

    static boolean isOn() {
        return !BraveShieldsContentSettings.ALLOW_RESOURCE.equals(
                BraveShieldsContentSettings.getTrackersPref());
    }

    static void set(Profile profile, boolean isOn) {
        BraveShieldsContentSettings.setTrackersPref(
                isOn
                        ? BraveShieldsContentSettings.DEFAULT
                        : BraveShieldsContentSettings.ALLOW_RESOURCE);
        if (isOn) blockOnEverySite(profile);
    }

    /** The first version could switch single sites off; there is no such switch any more. */
    private static void blockOnEverySite(Profile profile) {
        int shields = ContentSettingsType.BRAVE_SHIELDS;
        for (ContentSettingException site :
                new WebsitePreferenceBridge().getContentSettingsExceptions(profile, shields)) {
            if (site.getContentSetting() != ContentSetting.BLOCK
                    || EVERYWHERE.equals(site.getPrimaryPattern())) {
                continue;
            }
            WebsitePreferenceBridge.setContentSettingCustomScope(
                    profile,
                    shields,
                    site.getPrimaryPattern(),
                    site.getSecondaryPattern() == null ? "" : site.getSecondaryPattern(),
                    ContentSetting.DEFAULT);
        }
    }

    private FairAdBlocking() {}
}
