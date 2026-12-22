// Copyright 2026 The Music Browser Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

// Music Browser, Android: reports what a page plays. The rules are those of the
// iPhone app's PlaylistScript.js. Runs in every frame before the page's own
// scripts.
//
// report({event, ...}):
//   "playing"  media started being heard
//   "played"   that media was heard for 10 s outside an ad; sent once per song,
//              with what the page says about it
//   "ended"    a song that was reported as played ended
//
// removesAds: false when "Block ads" is off. An ad is then left to play, but it
// never counts as the song.
// isLoader: the hidden page that looks up a song's file again. It needs the ads
// gone and reports nothing.
//
// Everything the page or a browser version may lack is optional: a failure
// leaves the page's own behaviour as it was.
(function (report, removesAds, isLoader) {
  'use strict'

  const HEARD_SECONDS = 10

  // YouTube's players, as on iPhone: the video in the address or in the player
  // names the song, because one element plays all songs.
  const watchHost = window === window.top &&
    /^(?:(?:www|m|music)\.)?youtube\.com$/.test(location.hostname)
  const embedHost = window !== window.top &&
    /^(?:(?:www|m)\.)?youtube(?:-nocookie)?\.com$/.test(location.hostname) &&
    /^\/embed(?:\/|$)/.test(location.pathname)
  const playerHost = watchHost || embedHost
  const musicHost = location.hostname === 'music.youtube.com'

  function optional (setup) {
    try { setup() } catch { /* The page's own behaviour. */ }
  }

  // Wraps a page function so that it still looks like the browser's own.
  function wrap (owner, name, apply) {
    const original = owner?.[name]
    if (typeof original !== 'function') return
    owner[name] = new Proxy(original, { apply })
  }

  function text (value) {
    return typeof value === 'string' ? value.trim() : ''
  }

  function sourceOf (media) {
    return media.currentSrc || media.src || ''
  }

  function isAudible (media) {
    return !media.muted && media.volume > 0
  }

  // ---- Songs of a video player --------------------------------------------

  function watchID () {
    return watchHost && location.pathname === '/watch'
      ? new URLSearchParams(location.search).get('v')
      : null
  }

  function playerVideoID (media) {
    if (!embedHost) return watchID()
    const id = location.pathname.slice('/embed/'.length)
    if (/^[\w-]{11}$/.test(id)) return id
    // A player that loads its videos by API has no video in its address.
    return playerHints(media, true).data?.video_id ?? null
  }

  // What the markup around `media` says: `ad` is the element marked as showing
  // an ad, `data` the player's own name for its video.
  function playerHints (media, readMetadata = false) {
    const hints = {}
    try {
      for (let node = media; node; node = node.parentElement ?? node.getRootNode?.().host) {
        if (node !== media && /\bad[-_](?:showing|interrupting|playing)\b/i.test(node.className)) {
          hints.ad = node
        }
        if (playerHost && typeof node.getVideoData === 'function') {
          if (readMetadata) {
            const { video_id: id, title, author } = node.getVideoData() ?? {}
            if (typeof id === 'string' && /^[\w-]{11}$/.test(id) && typeof title === 'string') {
              hints.data = { video_id: id, title, author: text(author) }
            }
          }
          break
        }
      }
      // Media that isn't in the page, or is beside its marked player.
      if (!hints.ad && !playerHost) {
        hints.ad = document.querySelector('.ad-showing, .ad-interrupting') ?? undefined
      }
    } catch { /* No hints. */ }
    return hints
  }

  // Media Session belongs to the page, not to the media: right after a change of
  // song it can still name the previous one.
  let credits, previousCredits
  function observeCredits (id) {
    const session = navigator.mediaSession?.metadata
    if (credits?.id !== id) {
      previousCredits = credits
      credits = { id }
    }
    credits.title = text(session?.title)
    credits.artist = text(session?.artist)
    credits.page = document.title
  }

  // YouTube Music credits a compilation to its channel; only the queue pairs the
  // performer with the video.
  let queueCredits = new Map()
  function readQueueCredits (contents) {
    const found = new Map()
    const runsText = field => Array.isArray(field?.runs) &&
      field.runs.every(run => typeof run?.text === 'string')
      ? field.runs.map(run => run.text).join('').trim()
      : ''
    const visit = item => {
      if (!item || typeof item !== 'object') return
      if (typeof item.videoId === 'string' && item.shortBylineText) {
        const title = runsText(item.title)
        const artist = runsText(item.shortBylineText)
        if (title && artist) found.set(item.videoId, { title, artist })
        return
      }
      Object.values(item).forEach(visit)
    }
    visit(contents)
    if (!found.size) return
    // A later answer can hold only the songs to come.
    const id = watchID()
    if (!found.has(id) && queueCredits.has(id)) found.set(id, queueCredits.get(id))
    queueCredits = found
  }

  // ---- What the page says about a song ------------------------------------

  // The page's own picture (og:image) belongs to the page it came with. A page
  // that changes songs in place often leaves it as it was.
  function ogImage () {
    try {
      return text(document.querySelector('meta[property="og:image"]')?.content)
    } catch {
      return ''
    }
  }
  let pagePicture
  function notePagePicture () {
    pagePicture = { address: location.href.split('#')[0], url: ogImage() }
  }

  function webAddress (value) {
    if (!text(value)) return ''
    try {
      const url = new URL(value, document.baseURI)
      return url.protocol === 'https:' ? url.href : ''
    } catch {
      return ''
    }
  }

  function coverOf (media) {
    const size = image => Math.max(0, ...String(image?.sizes ?? '').split(/\s+/).map(s => parseInt(s) || 0))
    let artwork = []
    try { artwork = [...navigator.mediaSession?.metadata?.artwork ?? []] } catch { /* None. */ }
    artwork.sort((a, b) => size(b) - size(a))
    for (const image of artwork) {
      const url = webAddress(image?.src)
      if (url) return url
    }
    const url = ogImage()
    if (url && (!pagePicture || url !== pagePicture.url ||
        pagePicture.address === location.href.split('#')[0])) {
      return webAddress(url)
    }
    return webAddress(media.poster)
  }

  function describe (media) {
    const session = navigator.mediaSession?.metadata
    const title = text(session?.title)
    return {
      title: title || text(media.title) || text(document.title),
      artist: title ? text(session?.artist) : '',
      thumbnail: coverOf(media)
    }
  }

  // Null while the player shows no name yet: the next media time asks again.
  function describeVideo (media, id, data) {
    const stale = previousCredits && previousCredits.title === credits.title &&
      previousCredits.artist === credits.artist
    const session = stale ? null : credits
    const page = previousCredits?.page === credits.page ? '' : credits.page
    const queued = queueCredits.get(id)
    const title = text(queued?.title || session?.title || data?.title || page)
      .replace(/\s*[-–] YouTube(?: Music)?$/i, '').trim()
    const artist = text(queued?.artist || session?.artist || data?.author)
      .replace(/ - Topic$/, '').trim()
    if (!title || /^YouTube(?: Music)?$/i.test(title)) return null
    // Drop an exact repeat of the published artist; a hyphen alone doesn't say
    // which side is the artist.
    let song = title
    if (artist && title.startsWith(artist + ' - ')) song = title.slice(artist.length + 3)
    else if (artist && title.endsWith(' - ' + artist)) song = title.slice(0, -artist.length - 3)
    return {
      title: song,
      artist,
      thumbnail: stale ? '' : coverOf(media),
      songPage: `https://m.youtube.com/watch?v=${id}`
    }
  }

  // ---- Listening -----------------------------------------------------------

  let updateMarkedBreak

  function post (event, media, state, info = {}) {
    const src = sourceOf(media)
    try {
      report({
        event,
        src,
        // The file behind it can only be found through its page.
        isPageResolved: !src || src.startsWith('blob:'),
        isProtected: state.isProtected || !!media.mediaKeys,
        isUserStarted: navigator.userActivation?.hasBeenActive ?? true,
        // Radio, a call: there is no whole song to keep.
        isEndless: media.duration === Infinity,
        isAudible: isAudible(media),
        playedSeconds: state.seconds,
        duration: Number.isFinite(media.duration) && media.duration > 0 ? media.duration : 0,
        title: '',
        artist: '',
        thumbnail: '',
        songPage: '',
        ...info
      })
    } catch { /* The browser is gone. */ }
  }

  const watched = new WeakSet()
  function watch (media) {
    if (!(media instanceof HTMLMediaElement) || watched.has(media)) return
    watched.add(media)
    const state = { seconds: 0, lastTime: null, reported: false, isProtected: false, isHeard: false }

    const updateHeard = () => {
      const isHeard = !media.paused && isAudible(media)
      if (isHeard && !state.isHeard) post('playing', media, state)
      state.isHeard = isHeard
    }
    const restart = () => {
      state.seconds = 0
      state.lastTime = null
      state.reported = false
    }

    updateHeard()
    media.addEventListener('playing', updateHeard)
    media.addEventListener('volumechange', updateHeard)
    media.addEventListener('pause', () => {
      state.isHeard = false
      state.lastTime = null
    })
    media.addEventListener('seeked', () => { state.lastTime = media.currentTime })
    media.addEventListener('loadstart', () => {
      restart()
      state.isProtected = false
      state.isHeard = false
    })
    media.addEventListener('encrypted', () => { state.isProtected = true })
    media.addEventListener('timeupdate', () => {
      const now = media.currentTime
      const id = playerVideoID(media)
      const source = sourceOf(media)
      // Leaving a player's page while its song plays on is not a new song.
      const changed = (id !== null && id !== state.id) || source !== state.source
      const { ad, data } = playerHints(media, !!id && (changed || !state.reported))
      updateMarkedBreak?.(media, ad)
      if (changed || ad) {
        state.id = id
        state.source = source
        restart()
        if (ad) return
      }
      if (media.paused || media.seeking || !isAudible(media)) {
        state.lastTime = now
        return
      }
      if (id && !state.reported) {
        // The address can change before the media does; never count one song's
        // time for the next.
        if (data && data.video_id !== id) {
          restart()
          return
        }
        observeCredits(id)
      }
      if (state.lastTime !== null) {
        const heard = now - state.lastTime
        // A jump isn't listening. A page in the background reports once a second.
        if (heard > 0 && heard < 2 * Math.max(1, media.playbackRate || 1)) state.seconds += heard
      }
      state.lastTime = now
      if (state.reported || state.seconds < HEARD_SECONDS) return
      const info = id ? describeVideo(media, id, data) : describe(media)
      if (!info) return
      state.reported = true
      post('played', media, state, info)
    })
    media.addEventListener('ended', () => {
      state.isHeard = false
      state.lastTime = null
      if (state.reported) post('ended', media, state)
    })
  }

  function setupListening () {
    if (document.readyState === 'complete') notePagePicture()
    else window.addEventListener('load', notePagePicture, { once: true })
    // Media events don't bubble, but a capturing listener on the window sees them.
    window.addEventListener('play', event => watch(event.target), true)
    window.addEventListener('playing', event => watch(event.target), true)
    // Media that is not in the page, or in a shadow tree, never reaches it.
    wrap(HTMLMediaElement.prototype, 'play', (play, media, args) => {
      try { watch(media) } catch { /* Play as usual. */ }
      return Reflect.apply(play, media, args)
    })
  }

  // ---- Ads of the video player ---------------------------------------------

  // Takes the ad schedule out of the player's own data, so there is no break.
  function setupPlayerResponses () {
    const filter = value => {
      try {
        if (musicHost && value?.contents) readQueueCredits(value.contents)
        if (!removesAds) return value
        const player = value?.playerResponse ?? value
        if (!player?.videoDetails?.videoId || !player.playabilityStatus) return value
        const keys = Object.keys(player).filter(key =>
          /^(?:playerAds?|ad(?:Placements?|Slots?|Breaks?|BreakHeartbeatParams?))$/i.test(key))
        if (!keys.length) return value
        const content = { ...player }
        for (const key of keys) delete content[key]
        return player === value ? content : { ...value, playerResponse: content }
      } catch {
        return value
      }
    }

    optional(() => wrap(JSON, 'parse', (parse, target, args) => {
      const value = Reflect.apply(parse, target, args)
      const [source, reviver] = args
      return !reviver && typeof source === 'string' && (source.includes('"videoDetails"') ||
        (musicHost && source.includes('"shortBylineText"')))
        ? filter(value)
        : value
    }))
    optional(() => wrap(Response.prototype, 'json', (json, response, args) => {
      const result = Reflect.apply(json, response, args)
      return response.url?.startsWith(location.origin + '/youtubei/') ? result.then(filter) : result
    }))
    // The first page can carry its data inline.
    optional(() => {
      if (Object.getOwnPropertyDescriptor(window, 'ytInitialPlayerResponse')) return
      let response
      Object.defineProperty(window, 'ytInitialPlayerResponse', {
        configurable: true,
        enumerable: true,
        get () { return response },
        set (value) { response = filter(value) }
      })
    })
  }

  // A break that shows anyway: mute it and go to its end, never press the page's
  // buttons.
  function setupMarkedBreaks () {
    const breaks = new WeakMap()
    const skip = (media, ad = playerHints(media).ad) => {
      const state = breaks.get(media)
      if (!ad) {
        if (!state) return
        state.observer?.disconnect()
        if (!state.muted) media.muted = false
        breaks.delete(media)
        return
      }
      if (!state) {
        const observer = typeof MutationObserver === 'function'
          ? new MutationObserver(() => skip(media))
          : null
        observer?.observe(ad, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'disabled'] })
        breaks.set(media, { muted: media.muted, observer })
        media.muted = true
      }
      if (media.readyState > 0 && !media.seeking && !media.ended &&
          Number.isFinite(media.duration) && media.currentTime < media.duration) {
        media.currentTime = media.duration
      }
    }
    updateMarkedBreak = (media, ad) => {
      if (!!ad !== breaks.has(media)) skip(media, ad)
    }
    for (const event of ['loadedmetadata', 'playing', 'durationchange', 'ended']) {
      document.addEventListener(event, ({ target }) => {
        if (target instanceof HTMLMediaElement) skip(target)
      }, true)
    }
  }

  // The player's site must not hand its songs to its own app.
  function setupStayInBrowser () {
    const external = /^(?:youtube|vnd\.youtube|youtubemusic|intent):$/i
    document.addEventListener('click', event => {
      if (external.test(event.target?.closest?.('a[href]')?.protocol)) {
        event.preventDefault()
        event.stopImmediatePropagation()
      }
    }, true)
  }

  if (!isLoader) optional(setupListening)
  if (playerHost) {
    if (!isLoader) optional(setupStayInBrowser)
    if (removesAds) optional(setupMarkedBreaks)
    // Without its schedule an embedded player can wait for a break that never
    // comes; its breaks are skipped instead. As on iPhone, neither is it needed
    // on the desktop site.
    if (!embedHost && location.hostname !== 'www.youtube.com') optional(setupPlayerResponses)
  }
})
