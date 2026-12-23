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

  // ---- Streams ------------------------------------------------------------

  // A player that feeds its media itself first reads a list of the song's parts
  // (HLS). That list leads to the whole song, so its address stands for it.
  // Which list belongs to what plays is told by its length.
  const SAME_LENGTH_SECONDS = 2
  const MOST_STREAM_LISTS = 40
  const streamLists = []

  function readStreamList (address, content) {
    if (typeof content !== 'string' || !content.trimStart().startsWith('#EXTM3U')) return
    const url = webAddress(address)
    if (!url) return
    const lines = content.split(/\r?\n/).map(line => line.trim())
    const list = { url, seconds: 0, isProtected: false, children: new Set() }
    for (const line of lines) {
      if (line.startsWith('#EXTINF:')) {
        list.seconds += parseFloat(line.slice(8)) || 0
      } else if (/^#EXT-X-(?:SESSION-)?KEY:/.test(line)) {
        if (!/METHOD=NONE\b/.test(line)) list.isProtected = true
      } else if (line.startsWith('#EXT-X-MEDIA:') || (line && !line.startsWith('#'))) {
        const child = line.startsWith('#') ? line.match(/URI="([^"]+)"/)?.[1] : line
        if (child && lines.some(l => l.startsWith('#EXT-X-STREAM-INF'))) {
          list.children.add(new URL(child, url).href)
        }
      }
    }
    // Without its end it is a live stream: there is no whole song.
    if (!list.children.size && !lines.includes('#EXT-X-ENDLIST')) return
    const known = streamLists.findIndex(other => other.url === url)
    if (known >= 0) streamLists.splice(known, 1)
    streamLists.push(list)
    if (streamLists.length > MOST_STREAM_LISTS) streamLists.shift()
  }

  function streamListOf (media) {
    if (!Number.isFinite(media.duration) || media.duration <= 0) return null
    const away = list => Math.abs(list.seconds - media.duration)
    const list = streamLists
      .filter(list => list.seconds > 0 && away(list) <= SAME_LENGTH_SECONDS)
      .sort((a, b) => away(a) - away(b))[0]
    if (!list) return null
    // Sound and picture can be two lists; the one above them names both.
    const parent = streamLists.findLast(other => other.children.has(list.url))
    return { url: parent?.url ?? list.url, isProtected: list.isProtected }
  }

  function setupStreamLists () {
    const isList = (address, type) =>
      /mpegurl/i.test(type ?? '') || /\.m3u8?(?:$|[?#])/i.test(address ?? '')
    optional(() => wrap(window, 'fetch', (fetch, target, args) => {
      const answer = Reflect.apply(fetch, target, args)
      answer.then(response => {
        if (response.ok && isList(response.url, response.headers.get('content-type'))) {
          return response.clone().text().then(content => readStreamList(response.url, content))
        }
      }).catch(() => { /* The page's own to handle. */ })
      return answer
    }))
    optional(() => {
      const seen = new WeakSet()
      wrap(XMLHttpRequest.prototype, 'send', (send, request, args) => {
        optional(() => {
          if (seen.has(request)) return
          seen.add(request)
          request.addEventListener('load', () => optional(() => {
            if (!isList(request.responseURL, request.getResponseHeader('content-type'))) return
            const body = request.response
            readStreamList(request.responseURL,
              body instanceof ArrayBuffer ? new TextDecoder().decode(body) : body)
          }))
        })
        return Reflect.apply(send, request, args)
      })
    })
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

  // The names that came with the video itself. A page that hasn't followed its
  // player gives it, and Media Session, the title of the song before.
  function ownNames (player, id) {
    const details = player.getPlayerResponse?.()?.videoDetails
    if (details?.videoId !== id || !text(details.title)) return undefined
    const pictures = [...details.thumbnail?.thumbnails ?? []]
      .sort((a, b) => (b?.width ?? 0) - (a?.width ?? 0))
    return {
      title: text(details.title),
      author: text(details.author),
      thumbnail: webAddress(pictures[0]?.url)
    }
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
              optional(() => { hints.data.own = ownNames(node, id) })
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
    const size = image => Math.max(0, ...(String(image?.sizes ?? '').match(/\d+/g) ?? []).map(Number))
    let artwork = []
    // Without sizes the last one: lists go from small to large.
    try { artwork = [...navigator.mediaSession?.metadata?.artwork ?? []].reverse() } catch { /* None. */ }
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

  // The recordings a page lists for search engines (schema.org, JSON-LD). An
  // album's page names all its songs there and its player none of them.
  function pageRecordings () {
    const found = []
    const nameOf = value => text(Array.isArray(value) ? nameOf(value[0]) : value?.name ?? value)
    const visit = (node, artist) => {
      if (!node || typeof node !== 'object') return
      if (Array.isArray(node)) {
        node.forEach(item => visit(item, artist))
        return
      }
      const by = nameOf(node.byArtist) || artist
      if ([node['@type']].flat().includes('MusicRecording') && text(node.name)) {
        // "PT3M15S", and "P00H03M15S" as some write it.
        const [, hours, minutes, seconds] =
          String(node.duration ?? '').match(/^P(?:0D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:([\d.]+)S)?$/) ?? []
        found.push({
          title: text(node.name),
          artist: by,
          seconds: 3600 * (hours ?? 0) + 60 * (minutes ?? 0) + Number(seconds ?? 0),
          numbers: JSON.stringify(node).match(/\d{6,}/g) ?? []
        })
      }
      Object.values(node).forEach(item => visit(item, by))
    }
    try {
      for (const script of document.querySelectorAll('script[type="application/ld+json"]')) {
        optional(() => visit(JSON.parse(script.textContent), ''))
      }
    } catch { /* None. */ }
    return found
  }

  // By the song's number in the media's address, else by a length no other has.
  function recordingOf (media) {
    const recordings = pageRecordings()
    const numbers = new Set(sourceOf(media).split(/[?#]/)[0].match(/\d{6,}/g) ?? [])
    const named = recordings.filter(({ numbers: own }) => own.some(number => numbers.has(number)))
    if (named.length === 1) return named[0]
    const asLong = recordings.filter(({ seconds }) =>
      seconds > 0 && Math.abs(seconds - media.duration) <= 1.5)
    return asLong.length === 1 ? asLong[0] : null
  }

  function describe (media) {
    const session = navigator.mediaSession?.metadata
    const title = text(session?.title)
    const recording = title ? null : recordingOf(media)
    return {
      title: title || recording?.title || text(media.title) || text(document.title),
      artist: title ? text(session?.artist) : recording?.artist ?? '',
      thumbnail: coverOf(media)
    }
  }

  // Null while the player shows no name yet: the next media time asks again.
  function describeVideo (media, id, data) {
    const own = data?.own
    const stale = (previousCredits && previousCredits.title === credits.title &&
      previousCredits.artist === credits.artist) ||
      (own && credits.title && credits.title !== own.title)
    const session = stale ? null : credits
    const page = previousCredits?.page === credits.page ? '' : credits.page
    const queued = queueCredits.get(id)
    const title = text(queued?.title || session?.title || own?.title || data?.title || page)
      .replace(/\s*[-–] YouTube(?: Music)?$/i, '').trim()
    const artist = text(queued?.artist || session?.artist || own?.author || data?.author)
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
      thumbnail: stale ? own?.thumbnail ?? '' : coverOf(media),
      songPage: `https://m.youtube.com/watch?v=${id}`
    }
  }

  // ---- Frames in the background ---------------------------------------------

  // A page that isn't on the screen gets no animation frames. One that changes
  // songs there leaves part of its work waiting for the next frame, and does it
  // when the app is opened: then it puts the song before back and starts the
  // playing one again. So while the page is listened to, frames that don't come
  // are served by a timer: as quickly as on the screen, so that its work keeps
  // its order, but only a few a second to a page that asks for them all the time.
  const LATE_FRAME_MS = 100
  const QUICK_FRAME_MS = 16
  const SLOW_FRAME_MS = 250
  const MOST_QUICK_FRAMES = 120
  const LISTENING_MS = 60000
  const waitingFrames = new Map()
  let lastHeard = -Infinity
  let frameTimer = 0
  let requestFrame, cancelFrame
  let areFramesLate = false
  let quickFrames = MOST_QUICK_FRAMES
  let lastServed = 0

  function frameWait () {
    if (!areFramesLate) return LATE_FRAME_MS
    return quickFrames >= 1 ? QUICK_FRAME_MS : SLOW_FRAME_MS
  }

  function noteHeard () {
    lastHeard = performance.now()
    expectFrames()
  }

  function expectFrames () {
    if (frameTimer || !waitingFrames.size ||
        performance.now() - lastHeard > LISTENING_MS) return
    frameTimer = setTimeout(serveLateFrames, frameWait())
  }

  function serveLateFrames () {
    frameTimer = 0
    const now = performance.now()
    const wait = areFramesLate ? 0 : LATE_FRAME_MS
    const late = [...waitingFrames].filter(([, { since }]) => now - since >= wait)
    if (late.length) {
      // The browser's own next frame says that they come again.
      if (!areFramesLate) requestFrame(() => { areFramesLate = false })
      areFramesLate = true
      quickFrames = Math.min(MOST_QUICK_FRAMES,
        quickFrames + (now - lastServed) / SLOW_FRAME_MS) - 1
      lastServed = now
    }
    for (const [id, { callback }] of late) {
      // One of the others may have taken it back.
      if (!waitingFrames.delete(id)) continue
      cancelFrame(id)
      try { callback(now) } catch (error) { setTimeout(() => { throw error }) }
    }
    expectFrames()
  }

  function setupBackgroundFrames () {
    const cancel = window.cancelAnimationFrame
    if (typeof cancel !== 'function' || typeof window.requestAnimationFrame !== 'function') return
    wrap(window, 'cancelAnimationFrame', (cancel, target, args) => {
      waitingFrames.delete(args[0])
      return Reflect.apply(cancel, target, args)
    })
    // Without it a frame the page took back would still be served.
    if (window.cancelAnimationFrame === cancel) return
    cancelFrame = id => Reflect.apply(cancel, window, [id])
    requestFrame = window.requestAnimationFrame.bind(window)
    wrap(window, 'requestAnimationFrame', (request, target, args) => {
      const [callback] = args
      if (typeof callback !== 'function') return Reflect.apply(request, target, args)
      const id = Reflect.apply(request, target, [time => {
        waitingFrames.delete(id)
        callback(time)
      }])
      waitingFrames.set(id, { callback, since: performance.now() })
      expectFrames()
      return id
    })
  }

  // ---- Listening -----------------------------------------------------------

  let updateMarkedBreak

  function post (event, media, state, info = {}) {
    const own = sourceOf(media)
    const isFedByPage = !own || own.startsWith('blob:')
    // A video player's songs are named by their pages.
    const list = isFedByPage && !info.songPage ? streamListOf(media) : null
    try {
      report({
        event,
        src: list?.url ?? own,
        // The file behind it can only be found through its page.
        isPageResolved: isFedByPage && !list,
        // A shop's sample is all that a protected song shows of itself.
        isProtected: state.isProtected || !!media.mediaKeys || !!list?.isProtected ||
          (media.duration < 95 && /[-_/.]preview[-_/.]|audiopreview/i.test(own.split(/[?#]/)[0])),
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
      optional(noteHeard)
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

  // "Play a free sample song" opens our own page with this mark. Its player gets
  // the song a moment after the page.
  function setupSample () {
    if (location.href !== 'https://shikherverma.com/fairapps/fairmusicbrowser/listen/#play') return
    // Going back to the page later must not start it again.
    history.replaceState(history.state, '', location.pathname)
    let tries = 60
    const play = () => {
      const media = document.querySelector('audio[src], video[src]')
      if (media) media.play().catch(() => { /* Its own button is there. */ })
      else if (--tries > 0) setTimeout(play, 250)
    }
    window.addEventListener('load', play, { once: true })
  }

  if (!isLoader) optional(setupSample)
  if (!isLoader) optional(setupListening)
  if (!isLoader) optional(setupBackgroundFrames)
  if (!isLoader && !playerHost) optional(setupStreamLists)
  if (playerHost) {
    if (!isLoader) optional(setupStayInBrowser)
    if (removesAds) optional(setupMarkedBreaks)
    // Without its schedule an embedded player can wait for a break that never
    // comes; its breaks are skipped instead. As on iPhone, neither is it needed
    // on the desktop site.
    if (!embedHost && location.hostname !== 'www.youtube.com') optional(setupPlayerResponses)
  }
})
