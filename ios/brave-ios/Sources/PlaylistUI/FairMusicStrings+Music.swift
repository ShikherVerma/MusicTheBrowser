// Copyright 2026 The Music Browser Authors. MPL-2.0.

import Foundation
import Strings

// Fair Music Browser v2: the Music side's words (DESIGN 5). Keys are `FairMusic.*`; the
// i18n lane adds the translations to this module's `.lproj` tables.
extension Strings {
  enum FairMusicUI {
    // MARK: Library

    static let musicTitle = NSLocalizedString(
      "FairMusic.music.title",
      bundle: .module,
      value: "Music",
      comment: "Title of the music library screen."
    )
    static let songsOne = NSLocalizedString(
      "FairMusic.music.songs.one",
      bundle: .module,
      value: "1 song",
      comment: "Library summary when the list has exactly one song."
    )
    static let songsOther = NSLocalizedString(
      "FairMusic.music.songs.other",
      bundle: .module,
      value: "%@ songs",
      comment: "Library summary. %@ is the formatted number of songs, e.g. 212 songs."
    )
    static let freeLeft = NSLocalizedString(
      "FairMusic.music.freeLeft",
      bundle: .module,
      value: "%@ free left",
      comment:
        "Appended to the library summary near the free limit. %@ is the number of free songs left, e.g. 52 free left."
    )
    static let unlock = NSLocalizedString(
      "FairMusic.music.unlock",
      bundle: .module,
      value: "Unlock",
      comment: "Link beside the library summary near the free limit; opens the unlock sheet."
    )
    static let stillKeeping = NSLocalizedString(
      "FairMusic.music.stillKeeping",
      bundle: .module,
      value: "%@ still keeping…",
      comment: "Status line while songs are still being copied. %@ is a number, e.g. 1 still keeping…"
    )
    static let needInternet = NSLocalizedString(
      "FairMusic.music.needInternet",
      bundle: .module,
      value: "%@ need internet",
      comment: "Status line when some songs are not kept yet. %@ is a number, e.g. 2 need internet."
    )
    static let shuffle = NSLocalizedString(
      "FairMusic.music.shuffle",
      bundle: .module,
      value: "Shuffle",
      comment: "Button that plays the list in random order."
    )
    static let playAll = NSLocalizedString(
      "FairMusic.music.playAll",
      bundle: .module,
      value: "Play all",
      comment: "Button that plays the list from the top."
    )
    static let offline = NSLocalizedString(
      "FairMusic.music.offline",
      bundle: .module,
      value: "You're offline. Kept songs still play.",
      comment: "Notification above the library when the phone has no connection."
    )
    static let firstSongLabel = NSLocalizedString(
      "FairMusic.music.first.label",
      bundle: .module,
      value: "Kept",
      comment: "Small label above the one-time notification after the first song is kept."
    )
    static let firstSongTitle = NSLocalizedString(
      "FairMusic.music.first.title",
      bundle: .module,
      value: "Your first song is kept",
      comment: "Title of the one-time notification after the first song is kept."
    )
    static let firstSongBody = NSLocalizedString(
      "FairMusic.music.first.body",
      bundle: .module,
      value: "It plays here even in airplane mode.",
      comment: "Body of the one-time notification after the first song is kept."
    )
    static let unlocked = NSLocalizedString(
      "FairMusic.music.unlocked",
      bundle: .module,
      value: "Unlocked. Every song you play from now on is kept.",
      comment: "Notification shown once in the library after the unlock is bought or restored."
    )
    static let more = NSLocalizedString(
      "FairMusic.music.more",
      bundle: .module,
      value: "More",
      comment: "Accessibility label of the More (…) menu button."
    )
    static let settings = NSLocalizedString(
      "FairMusic.music.settings",
      bundle: .module,
      value: "Settings",
      comment: "More menu item that opens the app's settings."
    )
    static let close = NSLocalizedString(
      "FairMusic.common.close",
      bundle: .module,
      value: "Close",
      comment: "Accessibility label of the × button that closes a notification."
    )
    static let delete = NSLocalizedString(
      "FairMusic.music.delete",
      bundle: .module,
      value: "Delete",
      comment: "Menu item that deletes the playing song from this phone."
    )

    // MARK: Library shelf (v3 "Sleeve")

    static let playsOfflineOne = NSLocalizedString(
      "FairMusic.music.playsOffline.one",
      bundle: .module,
      value: "1 song, it plays offline",
      comment: "Library summary under the title when the only song is kept on the phone."
    )
    static let playsOfflineOther = NSLocalizedString(
      "FairMusic.music.playsOffline.other",
      bundle: .module,
      value: "%@ songs, every one plays offline",
      comment: "Library summary under the title when every song is kept on the phone. %@ is the number of songs, e.g. 392."
    )
    static let keptLately = NSLocalizedString(
      "FairMusic.music.keptLately",
      bundle: .module,
      value: "Kept lately",
      comment: "Heading of the shelf with the songs kept most recently. Also a queue name on Now Playing."
    )
    static let seeAll = NSLocalizedString(
      "FairMusic.music.seeAll",
      bundle: .module,
      value: "See all",
      comment: "Link beside Kept lately that scrolls to the full list of songs."
    )
    static let mixes = NSLocalizedString(
      "FairMusic.music.mixes",
      bundle: .module,
      value: "Mixes",
      comment: "Heading of the cards that group kept songs (by artist, kept this week, kept at night)."
    )
    static let mixesNote = NSLocalizedString(
      "FairMusic.music.mixesNote",
      bundle: .module,
      value: "From what you keep",
      comment: "Note beside the Mixes heading: the mixes are made from the songs you kept."
    )
    static let keptAfterDark = NSLocalizedString(
      "FairMusic.music.mix.afterDark",
      bundle: .module,
      value: "Kept after dark",
      comment: "Name of the mix of songs kept between 9 pm and 5 am."
    )
    static let thisWeek = NSLocalizedString(
      "FairMusic.music.mix.thisWeek",
      bundle: .module,
      value: "This week",
      comment: "Name of the mix of songs kept in the last 7 days."
    )
    static let playlists = NSLocalizedString(
      "FairMusic.music.playlists",
      bundle: .module,
      value: "Playlists",
      comment: "Heading of the list of the user's own playlists."
    )
    static let allSongs = NSLocalizedString(
      "FairMusic.music.allSongs",
      bundle: .module,
      value: "All songs",
      comment: "Heading of the list of every kept song; also a link back to it from a playlist."
    )
    static let playingFrom = NSLocalizedString(
      "FairMusic.player.playingFrom",
      bundle: .module,
      value: "Playing from",
      comment: "Small caps label over the name of the list Now Playing plays from, e.g. Playing from / Kept lately."
    )

    // MARK: Empty library

    static let emptyTitle = NSLocalizedString(
      "FairMusic.music.empty.title",
      bundle: .module,
      value: "No songs yet",
      comment: "Title of the empty library."
    )
    static let emptyBody = NSLocalizedString(
      "FairMusic.music.empty.body",
      bundle: .module,
      value: "Play a song on any website and it lands here.",
      comment: "Body of the empty library."
    )
    static let findMusic = NSLocalizedString(
      "FairMusic.music.empty.find",
      bundle: .module,
      value: "Find music",
      comment: "Primary button of the empty library; switches to Browse with the address field focused."
    )
    static let sampleSong = NSLocalizedString(
      "FairMusic.music.empty.sample",
      bundle: .module,
      value: "Play a free sample song",
      comment: "Link in the empty library that opens a free sample song page and plays it."
    )
    static let howItWorks = NSLocalizedString(
      "FairMusic.music.how",
      bundle: .module,
      value: "How it works",
      comment: "Heading above three short lines that explain the app."
    )
    static let howStep1 = NSLocalizedString(
      "FairMusic.music.how.1",
      bundle: .module,
      value: "You play a song on a website",
      comment: "First line of How it works."
    )
    static let howStep2 = NSLocalizedString(
      "FairMusic.music.how.2",
      bundle: .module,
      value: "It's kept here, automatically",
      comment: "Second line of How it works."
    )
    static let howStep3 = NSLocalizedString(
      "FairMusic.music.how.3",
      bundle: .module,
      value: "It plays again, even offline",
      comment: "Third line of How it works."
    )

    // MARK: Rows

    static let rowMeta = NSLocalizedString(
      "FairMusic.row.meta",
      bundle: .module,
      value: "%1$@ · %2$@",
      comment: "A song's second line: the artist or composer name, then the duration or state, e.g. Chopin · 2:11."
    )
    static let keeping = NSLocalizedString(
      "FairMusic.row.keeping",
      bundle: .module,
      value: "Keeping… %@",
      comment: "A song that is being copied for offline play. %@ is a percentage, e.g. Keeping… 64%."
    )
    static let notKeptTryAgain = NSLocalizedString(
      "FairMusic.row.failed",
      bundle: .module,
      value: "Not kept · Try again",
      comment: "A song whose copy failed; tapping it tries again."
    )
    static let needsInternet = NSLocalizedString(
      "FairMusic.row.needsInternet",
      bundle: .module,
      value: "Needs internet",
      comment: "A song that isn't kept yet while the phone is offline, so it can't play."
    )

    // MARK: Player

    static let playerClose = NSLocalizedString(
      "FairMusic.player.close",
      bundle: .module,
      value: "Close player",
      comment: "Accessibility label of the chevron that collapses Now Playing back to the library."
    )
    static let keptFrom = NSLocalizedString(
      "FairMusic.player.keptFrom",
      bundle: .module,
      value: "Kept from %@",
      comment: "Under the playing song; %@ is the website it came from. Tapping opens the page."
    )
    static let paused = NSLocalizedString(
      "FairMusic.player.paused",
      bundle: .module,
      value: "Paused",
      comment: "Mini player state when the song is paused."
    )
    static let sleepTimer = NSLocalizedString(
      "FairMusic.player.sleep",
      bundle: .module,
      value: "Sleep timer",
      comment: "Caption under the sleep timer button."
    )
    static let airPlay = NSLocalizedString(
      "FairMusic.player.airplay",
      bundle: .module,
      value: "AirPlay",
      comment: "Caption under the AirPlay button. Apple's name; keep it as is."
    )
    static let upNext = NSLocalizedString(
      "FairMusic.player.upNext",
      bundle: .module,
      value: "Up next",
      comment: "Caption under the button that shows the songs that play next."
    )
    static let playbackSpeed = NSLocalizedString(
      "FairMusic.player.speed",
      bundle: .module,
      value: "Playback speed",
      comment: "More menu item that changes the playback speed."
    )
    static let fullScreen = NSLocalizedString(
      "FairMusic.player.fullScreen",
      bundle: .module,
      value: "Full screen",
      comment: "More menu item that shows a video full screen."
    )
    static let openPage = NSLocalizedString(
      "FairMusic.player.openPage",
      bundle: .module,
      value: "Open page",
      comment: "More menu item that opens the song's web page in Browse."
    )
    static let share = NSLocalizedString(
      "FairMusic.player.share",
      bundle: .module,
      value: "Share",
      comment: "More menu item that shares the song's web page."
    )

    // MARK: Unlock sheet

    static let unlockOverline = NSLocalizedString(
      "FairMusic.unlock.overline",
      bundle: .module,
      value: "Fair Music Browser",
      comment: "Small line above the unlock sheet's title. The app's name."
    )
    static let unlockTitle = NSLocalizedString(
      "FairMusic.unlock.title",
      bundle: .module,
      value: "Keep every song you play",
      comment: "Title of the unlock sheet."
    )
    static let unlockCount = NSLocalizedString(
      "FairMusic.unlock.count",
      bundle: .module,
      value: "%1$@ of %2$@ free songs kept",
      comment: "How many of the free songs are used, e.g. 1,000 of 1,000 free songs kept."
    )
    static let unlockNotKept = NSLocalizedString(
      "FairMusic.unlock.notKept",
      bundle: .module,
      value: "Not kept",
      comment: "Label under the empty dashed sleeve when the refused song has no title."
    )
    static let unlockReassure = NSLocalizedString(
      "FairMusic.unlock.reassure",
      bundle: .module,
      value: "Your %1$@ songs stay and play offline. %2$@ still plays here, it just isn't kept.",
      comment:
        "First line of the unlock sheet. %1$@ is the number of kept songs, %2$@ is the title of the song that wasn't kept."
    )
    static let unlockReassureNoTitle = NSLocalizedString(
      "FairMusic.unlock.reassure.noTitle",
      bundle: .module,
      value: "Your %@ songs stay and play offline. This song still plays here, it just isn't kept.",
      comment: "First line of the unlock sheet when the song has no title. %@ is the number of kept songs."
    )
    static let unlockBody = NSLocalizedString(
      "FairMusic.unlock.body",
      bundle: .module,
      value: "Unlock once to keep every song you play from now on.",
      comment: "The offer on the unlock sheet."
    )
    static let unlockTerms = NSLocalizedString(
      "FairMusic.unlock.terms",
      bundle: .module,
      value: "One payment. No subscription. No account.",
      comment: "Terms line on the unlock sheet."
    )
    static let unlockBuy = NSLocalizedString(
      "FairMusic.unlock.buy",
      bundle: .module,
      value: "Unlock for %@",
      comment: "Purchase button. %@ is the App Store's localised price, e.g. Unlock for $4.99."
    )
    static let unlockLoading = NSLocalizedString(
      "FairMusic.unlock.loading",
      bundle: .module,
      value: "Unlock",
      comment: "Purchase button label while the price is loading."
    )
    static let unlockBuying = NSLocalizedString(
      "FairMusic.unlock.buying",
      bundle: .module,
      value: "Unlocking…",
      comment: "Purchase button label while the purchase runs."
    )
    static let unlockRestore = NSLocalizedString(
      "FairMusic.unlock.restore",
      bundle: .module,
      value: "Restore purchase",
      comment: "Link that restores an earlier purchase."
    )
    static let unlockNotNow = NSLocalizedString(
      "FairMusic.unlock.notNow",
      bundle: .module,
      value: "Not now",
      comment: "Link that closes the unlock sheet."
    )
    static let unlockNoPrice = NSLocalizedString(
      "FairMusic.unlock.noPrice",
      bundle: .module,
      value: "Price unavailable",
      comment: "Disabled purchase button when the App Store can't be reached."
    )
    static let unlockNoStore = NSLocalizedString(
      "FairMusic.unlock.noStore",
      bundle: .module,
      value: "Can't reach the App Store. Try again later.",
      comment: "Helper under the purchase button when the App Store can't be reached."
    )
    static let unlockFailed = NSLocalizedString(
      "FairMusic.unlock.failed",
      bundle: .module,
      value: "The purchase didn't go through. You weren't charged.",
      comment: "Error under the purchase button."
    )
    static let unlockNothing = NSLocalizedString(
      "FairMusic.unlock.nothing",
      bundle: .module,
      value: "No purchase found for this Apple Account.",
      comment: "Helper after Restore purchase finds nothing."
    )
    static let unlockPending = NSLocalizedString(
      "FairMusic.unlock.pending",
      bundle: .module,
      value: "Waiting for approval. Your songs stay and play.",
      comment: "Helper when the purchase waits for approval, e.g. Ask to Buy."
    )
    static let unlockUnverified = NSLocalizedString(
      "FairMusic.unlock.unverified",
      bundle: .module,
      value: "The purchase couldn't be checked. Try Restore purchase.",
      comment: "Error when the App Store's receipt for the purchase can't be verified."
    )
    static let unlockRestoreFailed = NSLocalizedString(
      "FairMusic.unlock.restoreFailed",
      bundle: .module,
      value: "Can't restore right now. Try again later.",
      comment: "Error when Restore purchase can't reach the App Store."
    )
  }
}
