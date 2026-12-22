// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Strings

// Fair Music Browser v2: the Browse side's strings (Home, the kept moment, the address field,
// Settings, More Fair apps, Language). English source; the i18n lane adds `FairMusic.strings`.
extension Strings {
  enum FairBrowse {
    // MARK: Home

    static let homeOverline = NSLocalizedString(
      "FairMusic.home.overline",
      tableName: "FairMusic",
      bundle: .module,
      value: "Fair Music Browser",
      comment: "Overline above the Home title. The app's name, a brand."
    )
    static let homeTitle = NSLocalizedString(
      "FairMusic.home.title",
      tableName: "FairMusic",
      bundle: .module,
      value: "Find a song to play",
      comment: "Home's title on the browser's new tab page."
    )
    static let homeBody = NSLocalizedString(
      "FairMusic.home.body",
      tableName: "FairMusic",
      bundle: .module,
      value: "Anything you play is kept in Music, ready to play offline.",
      comment: "One line under Home's title on first run."
    )
    static let homeStartFirstRun = NSLocalizedString(
      "FairMusic.home.start.firstRun",
      tableName: "FairMusic",
      bundle: .module,
      value: "Or start with",
      comment: "Heading above the start tiles on first run, below the sample-song button."
    )
    static let homeStartReturning = NSLocalizedString(
      "FairMusic.home.start.returning",
      tableName: "FairMusic",
      bundle: .module,
      value: "Start with",
      comment: "Heading above the start tiles once songs are kept."
    )
    static let homeTilePiano = NSLocalizedString(
      "FairMusic.home.tile.piano",
      tableName: "FairMusic",
      bundle: .module,
      value: "Piano",
      comment: "Start tile: a kind of music."
    )
    static let homeTileJazz = NSLocalizedString(
      "FairMusic.home.tile.jazz",
      tableName: "FairMusic",
      bundle: .module,
      value: "Jazz",
      comment: "Start tile: a kind of music."
    )
    static let homeTileLofi = NSLocalizedString(
      "FairMusic.home.tile.lofi",
      tableName: "FairMusic",
      bundle: .module,
      value: "Lo-fi",
      comment: "Start tile: a kind of music."
    )
    static let homeTileClassicalGuitar = NSLocalizedString(
      "FairMusic.home.tile.classicalGuitar",
      tableName: "FairMusic",
      bundle: .module,
      value: "Classical guitar",
      comment: "Start tile: a kind of music."
    )
    static let homeTileFilmScores = NSLocalizedString(
      "FairMusic.home.tile.filmScores",
      tableName: "FairMusic",
      bundle: .module,
      value: "Film scores",
      comment: "Start tile: a kind of music."
    )
    static let homeTileChoir = NSLocalizedString(
      "FairMusic.home.tile.choir",
      tableName: "FairMusic",
      bundle: .module,
      value: "Choir",
      comment: "Start tile: a kind of music."
    )
    static let homeTileQuery = NSLocalizedString(
      "FairMusic.home.tile.query",
      tableName: "FairMusic",
      bundle: .module,
      value: "%@ music",
      comment: "The web search a start tile runs. %@ is the tile's name, e.g. 'Piano music'."
    )
    static let homeTileA11yHint = NSLocalizedString(
      "FairMusic.home.tile.a11yHint",
      tableName: "FairMusic",
      bundle: .module,
      value: "Searches the web",
      comment: "VoiceOver hint on a start tile."
    )
    static let homeSample = NSLocalizedString(
      "FairMusic.home.sample",
      tableName: "FairMusic",
      bundle: .module,
      value: "Play a free sample song",
      comment: "First-run primary button: opens a free sample song page and plays it."
    )
    static let homeHint = NSLocalizedString(
      "FairMusic.home.hint",
      tableName: "FairMusic",
      bundle: .module,
      value: "Open a result and press play",
      comment: "One-line hint above the address field on a search results page, until the first song is kept."
    )
    static let homeKept = NSLocalizedString(
      "FairMusic.home.kept",
      tableName: "FairMusic",
      bundle: .module,
      value: "Kept lately",
      comment: "Heading of the row of the newest songs kept in Music."
    )
    static let homeAllMusic = NSLocalizedString(
      "FairMusic.home.allMusic",
      tableName: "FairMusic",
      bundle: .module,
      value: "All music",
      comment: "Link beside 'Kept lately' that opens the Music library."
    )
    static let homeShowing = NSLocalizedString(
      "FairMusic.home.showing",
      tableName: "FairMusic",
      bundle: .module,
      value: "Showing %@",
      comment: "Home line on a non-English phone. %@ is the language's own name, e.g. 'Español'."
    )
    static let homeShowingChange = NSLocalizedString(
      "FairMusic.home.showing.change",
      tableName: "FairMusic",
      bundle: .module,
      value: "Change",
      comment: "Link after 'Showing <language>' that opens the Language screen."
    )
    static let homeIllustrationA11y = NSLocalizedString(
      "FairMusic.home.illustration.a11y",
      tableName: "FairMusic",
      bundle: .module,
      value: "A web page playing a song, and the song kept in Music",
      comment: "VoiceOver label of Home's first-run drawing."
    )

    // MARK: Address field

    static let addressPlaceholder = NSLocalizedString(
      "FairMusic.address.placeholder",
      tableName: "FairMusic",
      bundle: .module,
      value: "Search for a song or artist",
      comment: "Placeholder of the empty address field."
    )
    static let addressKeeping = NSLocalizedString(
      "FairMusic.address.keeping",
      tableName: "FairMusic",
      bundle: .module,
      value: "Keeping",
      comment: "Address-field status while the page's song is being kept in Music."
    )
    static let addressKept = NSLocalizedString(
      "FairMusic.address.kept",
      tableName: "FairMusic",
      bundle: .module,
      value: "Kept",
      comment: "Address-field status once the page's song is kept in Music."
    )
    static let addressNotKept = NSLocalizedString(
      "FairMusic.address.notKept",
      tableName: "FairMusic",
      bundle: .module,
      value: "Not kept",
      comment: "Address-field status when the page's song can't be kept. A tap explains why."
    )

    // MARK: Toasts

    static let toastKeeping = NSLocalizedString(
      "FairMusic.toast.keeping",
      tableName: "FairMusic",
      bundle: .module,
      value: "Keeping in Music…",
      comment: "Toast title while a played song is being kept in Music."
    )
    static let toastKept = NSLocalizedString(
      "FairMusic.toast.kept",
      tableName: "FairMusic",
      bundle: .module,
      value: "Kept in Music",
      comment: "Toast title once a played song is kept in Music."
    )
    static let toastKeptSub = NSLocalizedString(
      "FairMusic.toast.kept.sub",
      tableName: "FairMusic",
      bundle: .module,
      value: "Plays offline from now on",
      comment: "Toast line under 'Kept in Music'."
    )
    static let menuOpen = NSLocalizedString(
      "FairMusic.menu.open",
      tableName: "FairMusic",
      bundle: .module,
      value: "Open",
      comment: "Long-press menu action that opens a link, bookmark or history page."
    )
    static let toastOpen = NSLocalizedString(
      "FairMusic.toast.open",
      tableName: "FairMusic",
      bundle: .module,
      value: "Open",
      comment: "Toast action that opens the kept song in Music."
    )
    static let toastDRM = NSLocalizedString(
      "FairMusic.toast.drm",
      tableName: "FairMusic",
      bundle: .module,
      value: "Can't keep this one",
      comment: "Toast title when the site protects its stream so it can't be kept."
    )
    static let toastDRMSub = NSLocalizedString(
      "FairMusic.toast.drm.sub",
      tableName: "FairMusic",
      bundle: .module,
      value: "The site protects it. It still plays here.",
      comment: "Toast line under 'Can't keep this one'."
    )
    static let toastLimit = NSLocalizedString(
      "FairMusic.toast.limit",
      tableName: "FairMusic",
      bundle: .module,
      value: "Free songs used up",
      comment: "Toast title when the free songs are used up."
    )
    static let toastLimitSub = NSLocalizedString(
      "FairMusic.toast.limit.sub",
      tableName: "FairMusic",
      bundle: .module,
      value: "This one still plays here",
      comment: "Toast line under 'Free songs used up'."
    )
    static let toastNotKept = NSLocalizedString(
      "FairMusic.toast.notKept",
      tableName: "FairMusic",
      bundle: .module,
      value: "Not kept from this page",
      comment: "Toast title when a played song wasn't kept and the reason is unknown."
    )
    static let toastNotKeptSub = NSLocalizedString(
      "FairMusic.toast.notKept.sub",
      tableName: "FairMusic",
      bundle: .module,
      value: "It still plays here",
      comment: "Toast line under 'Not kept from this page'."
    )
    static let toastUnlock = NSLocalizedString(
      "FairMusic.toast.unlock",
      tableName: "FairMusic",
      bundle: .module,
      value: "Unlock",
      comment: "Toast action that opens the unlock sheet."
    )
    static let toastFailed = NSLocalizedString(
      "FairMusic.toast.failed",
      tableName: "FairMusic",
      bundle: .module,
      value: "Couldn't keep this song",
      comment: "Toast title when keeping a song failed."
    )
    static let toastFailedSub = NSLocalizedString(
      "FairMusic.toast.failed.sub",
      tableName: "FairMusic",
      bundle: .module,
      value: "The connection dropped",
      comment: "Toast line under 'Couldn't keep this song'."
    )
    static let toastRetry = NSLocalizedString(
      "FairMusic.toast.retry",
      tableName: "FairMusic",
      bundle: .module,
      value: "Try again",
      comment: "Toast action that tries to keep the song again."
    )

    // MARK: Settings

    static let settingsTitle = NSLocalizedString(
      "FairMusic.settings.title",
      tableName: "FairMusic",
      bundle: .module,
      value: "Settings",
      comment: "Settings screen title."
    )
    static let settingsDone = NSLocalizedString(
      "FairMusic.settings.done",
      tableName: "FairMusic",
      bundle: .module,
      value: "Done",
      comment: "Button that closes Settings."
    )
    static let settingsKept = NSLocalizedString(
      "FairMusic.settings.kept",
      tableName: "FairMusic",
      bundle: .module,
      value: "Songs kept",
      comment: "Heading of the block that counts kept songs."
    )
    static let settingsKeptFree = NSLocalizedString(
      "FairMusic.settings.kept.free",
      tableName: "FairMusic",
      bundle: .module,
      value: "%1$@ of %2$@ free",
      comment: "Kept-songs count before the unlock, e.g. '212 of 1,000 free'."
    )
    static let settingsKeptUnlimited = NSLocalizedString(
      "FairMusic.settings.kept.unlimited",
      tableName: "FairMusic",
      bundle: .module,
      value: "%@ · unlimited",
      comment: "Kept-songs count after the unlock, e.g. '212 · unlimited'."
    )
    static let settingsUnlockFor = NSLocalizedString(
      "FairMusic.settings.unlock.buy",
      tableName: "FairMusic",
      bundle: .module,
      value: "Unlock for %@",
      comment: "Button that opens the unlock sheet. %@ is the store's localised price."
    )
    static let settingsUnlock = NSLocalizedString(
      "FairMusic.settings.unlock",
      tableName: "FairMusic",
      bundle: .module,
      value: "Unlock",
      comment: "Unlock button label while the price isn't known."
    )
    static let settingsRestore = NSLocalizedString(
      "FairMusic.settings.restore",
      tableName: "FairMusic",
      bundle: .module,
      value: "Restore purchase",
      comment: "Button that restores the one-time purchase."
    )
    static let settingsPlaying = NSLocalizedString(
      "FairMusic.settings.playing",
      tableName: "FairMusic",
      bundle: .module,
      value: "Playing",
      comment: "Settings section heading for playback and browsing options."
    )
    static let settingsAds = NSLocalizedString(
      "FairMusic.settings.ads",
      tableName: "FairMusic",
      bundle: .module,
      value: "Block ads",
      comment: "Switch that blocks ads."
    )
    static let settingsAdsHelper = NSLocalizedString(
      "FairMusic.settings.ads.helper",
      tableName: "FairMusic",
      bundle: .module,
      value: "On every website",
      comment: "Helper line under 'Block ads'."
    )
    static let settingsLanguage = NSLocalizedString(
      "FairMusic.settings.language",
      tableName: "FairMusic",
      bundle: .module,
      value: "Language",
      comment: "Row and screen that pick the app's language."
    )
    static let settingsLanguageDefault = NSLocalizedString(
      "FairMusic.settings.language.default",
      tableName: "FairMusic",
      bundle: .module,
      value: "Phone default",
      comment: "Language choice that follows the phone's language."
    )
    static let settingsLanguageRelaunch = NSLocalizedString(
      "FairMusic.settings.language.relaunch",
      tableName: "FairMusic",
      bundle: .module,
      value: "Close and reopen Fair Music Browser to switch to %@.",
      comment: "Note after picking a language. %@ is the language's own name."
    )
    static let settingsClearHistory = NSLocalizedString(
      "FairMusic.settings.clearHistory",
      tableName: "FairMusic",
      bundle: .module,
      value: "Clear web history",
      comment: "Row that opens the screen to clear browsing data. It never clears Music."
    )
    static let settingsMoreFair = NSLocalizedString(
      "FairMusic.settings.moreFair",
      tableName: "FairMusic",
      bundle: .module,
      value: "More Fair apps",
      comment: "Settings section with other Fair apps."
    )
    static let settingsSeeAll = NSLocalizedString(
      "FairMusic.settings.seeAll",
      tableName: "FairMusic",
      bundle: .module,
      value: "See all Fair apps",
      comment: "Row that opens the list of every Fair app."
    )
    static let settingsAbout = NSLocalizedString(
      "FairMusic.settings.about",
      tableName: "FairMusic",
      bundle: .module,
      value: "About",
      comment: "Settings section heading."
    )
    static let settingsPrivacy = NSLocalizedString(
      "FairMusic.settings.privacy",
      tableName: "FairMusic",
      bundle: .module,
      value: "Privacy policy",
      comment: "Row that opens the privacy policy."
    )
    static let settingsLicences = NSLocalizedString(
      "FairMusic.settings.licences",
      tableName: "FairMusic",
      bundle: .module,
      value: "Open-source licences",
      comment: "Row that opens the open-source licence notices."
    )
    static let settingsVersion = NSLocalizedString(
      "FairMusic.settings.version",
      tableName: "FairMusic",
      bundle: .module,
      value: "Version",
      comment: "Row showing the app version."
    )

    // MARK: More Fair apps

    static let moreFairApps = NSLocalizedString(
      "FairMusic.moreFair.apps",
      tableName: "FairMusic",
      bundle: .module,
      value: "Fair Apps",
      comment: "Section heading on the More Fair apps screen. 'Fair Apps' is a brand."
    )
    static let moreFairGames = NSLocalizedString(
      "FairMusic.moreFair.games",
      tableName: "FairMusic",
      bundle: .module,
      value: "Fair Games",
      comment: "Section heading on the More Fair apps screen. 'Fair Games' is a brand."
    )

    // MARK: Common

    static let close = NSLocalizedString(
      "FairMusic.common.close",
      tableName: "FairMusic",
      bundle: .module,
      value: "Close",
      comment: "VoiceOver label of a close (×) button."
    )
  }
}
