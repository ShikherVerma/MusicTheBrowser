// Copyright (c) 2022 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

// MARK: - Media Detection

window.__firefox__.includeOnce("Playlist", function($) {
  function is_nan(value) {
    return typeof value === "number" && value !== value;
  }

  function is_infinite(value) {
    return typeof value === "number" && (value === Infinity || value === -Infinity);
  }

  function clamp_duration(value) {
    if (is_nan(value)) {
      return 0.0;
    }

    if (is_infinite(value)) {
      return Number.MAX_VALUE;
    }
    return value;
  }

  // Algorithm:
  // Generate a random number from 0 to 256
  // Roll-Over clamp to the range [0, 15]
  // If the index is 13, set it to 4.
  // If the index is 17, clamp it to [0, 3]
  // Subtract that number from 15 (XOR) and convert the result to hex.
  function uuid_v4() {
    // X >> 2 = X / 4 (integer division)

    // AND-ing (15 >> 0) roll-over clamps to 15
    // AND-ing (15 >> 2) roll-over clamps to 3
    // So '8' digit is clamped to 3 (inclusive) and all others clamped to 15 (inclusive).

    // 0 XOR 15 = 15
    // 1 XOR 15 = 14
    // 8 XOR 15 = 7
    // So N XOR 15 = 15 - N

    // UUID string format generated with array appending
    // Results in "10000000-1000-4000-8000-100000000000".replace(...)
    return ([1e7]+-1e3+-4e3+-8e3+-1e11).replace(/[018]/g, (X) => {
      return (X ^ (crypto.getRandomValues(new Uint8Array(1))[0] & (15 >> (X >> 2)))).toString(16);
    });
  }

  function tagNode(node) {
    if (node) {
      if (!node.$<tagUUID>) {
        node.addEventListener('webkitpresentationmodechanged', (e) => e.stopPropagation(), true);
      }

      // This is awful on dynamic websites.
      // Some websites are now using the re-using video tag even if the page itself, and the history changes.
      // I no longer have a proper way to detect if a video was already detected.
      // IE: If a page has TWO videos on it, there is no way to display which was already added, as we have to now rely on PageURL
      // or video src (or <source> tag)
      node.$<tagUUID> = uuid_v4();
    }
  }

  let sendMessage = $(function(name, node, target, type, detected) {
    $(function() {
      var location = "";
      var pageTitle = "";

      try {
        location = window.top.location.href;
        pageTitle = window.top.document.title;
      } catch(error) {
        location = window.location.href;
        pageTitle = document.title;
      }

      $.postNativeMessage('$<message_handler>', {
        "securityToken": SECURITY_TOKEN,
        "name": name,
        "src": node.src,
        "pageSrc": location,
        "pageTitle": pageTitle,
        "mimeType": type,
        "duration": clamp_duration(target.duration),
        "detected": detected,
        "tagId": target.$<tagUUID>,
        "invisible": !target.parentNode
      });
    })();
  });

  function isVideoNode(node) {
    return node.constructor.name === 'HTMLVideoElement' || node.tagName === 'VIDEO';
  }

  function isAudioNode(node) {
    return node.constructor.name === 'HTMLAudioElement' || node.tagName === 'AUDIO';
  }

  function isSourceNode(node) {
    return node.constructor.name === 'HTMLSourceElement' || node.tagName === "SOURCE";
  }

  function notifyNode(target, type, detected, ignoreSource) {
    if (target) {
      var name = target.title;
      if (!name || name == "") {
        try {
          name = window.top.document.title;
        } catch(error) {
          name = document.title;
        }
      }
      // Fair Music Browser: a page that publishes its song in Media Session names it and its
      // artist there ("Title – Artist", as the watch reporter writes it).
      try {
        const session = navigator.mediaSession?.metadata;
        const title = String(session?.title || '').trim();
        const artist = String(session?.artist || '').trim();
        if (title) name = artist ? `${title} – ${artist}` : title;
      } catch { /* Media Session is optional. */ }

      if (!type || type == "") {
        if (isVideoNode(target)) {
          type = 'video';
        }

        if (isAudioNode(target)) {
          type = 'audio';
        }

        if (isSourceNode(target)) {
          if (isVideoNode(target.parentNode)) {
            type = 'video'
          } else {
            type = 'audio'
          }
        }
      }

      if (ignoreSource || (target.src && target.src !== "")) {
        tagNode(target);
        sendMessage(name, target, target, type, detected);
      }
      else {
        for (node of target.children) {
          if (isSourceNode(node)) {
            if (node.src && node.src !== "") {
              tagNode(target);
              sendMessage(name, node, target, type, detected);
            }
          }
        }
      }
    }
  }

  function isElementVisible(page, e) {
    if (!!(e.offsetWidth && e.offsetHeight && e.getClientRects().length)) {
      return true;
    }

    var style = page.getComputedStyle(e);
    return style.width != 0 &&
           style.height !== 0 &&
           style.opacity > 0 &&
           style.display !== 'none' &&
           style.visibility !== 'hidden';
  }

  function getAllVideoElements() {
    return [...document.querySelectorAll('video')].reverse();
  }

  function getAllAudioElements() {
    return [...document.querySelectorAll('audio')].reverse();
  }

  function setupLongPress() {
    Object.defineProperty(window.__firefox__, '$<playlistLongPressed>', {
      enumerable: false,
      configurable: false,
      writable: false,
      value:
      function(localX, localY, token) {
        if (token != SECURITY_TOKEN) {
          return;
        }

        function execute(page, offsetX, offsetY) {
          var targets = page.document.elementsFromPoint(localX - offsetX, localY - offsetY).filter((e) => {
            return isVideoNode(e) || isAudioNode(e);
          }).filter((e) => {
            return isElementVisible(page, e);
          });


          if (targets.length == 0) {
            var targetAudio = page.document.querySelector('audio');
            if (targetAudio) {
              tagNode(targetAudio);
              notifyNode(targetAudio, 'audio', false, false);
            }
            return;
          }

          var targetVideo = targets[0];
          if (targetVideo) {
            tagNode(targetVideo);
            notifyNode(targetVideo, 'video', false, false);
          }
        }

        // Any videos in the current `window.document`
        // will have an offset of (0, 0) relative to the window.
        execute(window, 0, 0);

        // Any videos in a `iframe.contentWindow.document`
        // will have an offset of (0, 0) relative to its contentWindow.
        // However, it will have an offset of (X, Y) relative to the current window.
        try {
          for (frame of document.querySelectorAll('iframe')) {
            // Get the frame's bounds relative to the current window.
            var bounds = frame.getBoundingClientRect();
            execute(frame.contentWindow, bounds.left, bounds.top);
          }
        } catch {}
      }
    });
  }

  // MARK: ---------------------------------------

  function setupDetector() {
    function onReady(fn) {
      if (document.readyState === "complete" || document.readyState === "ready") {
        fn();
      } else {
        document.addEventListener("DOMContentLoaded", fn);
      }
    }

    function observePage() {
      Object.defineProperty(HTMLMediaElement.prototype, '$<tagUUID>', {
        enumerable: false,
        configurable: false,
        writable: true,
        value: null
      });

      var descriptor = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
      if (descriptor) {
        Object.defineProperty(HTMLMediaElement.prototype, 'src', {
          enumerable: descriptor.enumerable,
          configurable: descriptor.configurable,
          get: function() {
            return descriptor.get.call(this);
          },
          set: function(value) {
            descriptor.set.call(this, value);

            if (this instanceof HTMLVideoElement) {
              notifyNode(this, 'video', true, false);
            } else if (this instanceof HTMLAudioElement) {
              notifyNode(this, 'audio', true, false);
              setTimeout(() => checkPageForVideos(false), 100);
            }
          }
        });
      }

      var setVideoAttribute = HTMLVideoElement.prototype.setAttribute;
      HTMLVideoElement.prototype.setAttribute = function(key, value) {
        setVideoAttribute.call(this, key, value);
        if (key.toLowerCase() == 'src') {
          notifyNode(this, 'video', true, false);
        }
      };

      var setAudioAttribute = HTMLAudioElement.prototype.setAttribute;
      HTMLAudioElement.prototype.setAttribute = function(key, value) {
        setAudioAttribute.call(this, key, value);
        if (key.toLowerCase() == 'src') {
          notifyNode(this, 'audio', true, false);

          // Instead of using an interval and polling,
          // we can check the page after a short period when an audio source has been setup.
          setTimeout(() => checkPageForVideos(false), 100);
        }
      };

      function checkPageForVideos(ignoreSource) {
        function fetchMedia() {
          let videos = getAllVideoElements();
          let audios = getAllAudioElements();

          if (videos.length == 0 && audios.length == 0) {
            setTimeout(function() {
              $.postNativeMessage('$<message_handler>', {
                "securityToken": SECURITY_TOKEN,
                "state": "cancel"
              });
            }, 10000);
            return;
          }

          videos.forEach(function(node) {
            notifyNode(node, 'video', true, ignoreSource);
          });

          audios.forEach(function(node) {
            notifyNode(node, 'audio', true, ignoreSource);
          });
        }
        
        onReady(function() {
          fetchMedia();

          $(function() {
            $.postNativeMessage('$<message_handler>', {
              "securityToken": SECURITY_TOKEN,
              "state": document.readyState
            });
          })();
        });
        
        fetchMedia();
        
        // Do one last check (if the page took too long to load - DailyMotion)
        setTimeout(function() {
          fetchMedia();
        }, 5000);
      }

      // Needed for Japanese videos like tver.jp which literally never loads automatically
      Object.defineProperty(window.__firefox__, '$<playlistProcessDocumentLoad>', {
        enumerable: false,
        configurable: false,
        writable: false,
        value:
        function() {
          checkPageForVideos(true);
        }
      });

      checkPageForVideos(false);
    }

    observePage();
  }

  function setupTagNode() {
      Object.defineProperty(window.__firefox__, '$<mediaCurrentTimeFromTag>', {
        enumerable: false,
        configurable: false,
        writable: false,
        value:
        function(tag, token) {
          if (token != SECURITY_TOKEN) {
            return;
          }

          for (const element of getAllVideoElements()) {
            if (element.$<tagUUID> == tag) {
              return clamp_duration(element.currentTime);
            }
          }

          for (const element of getAllAudioElements()) {
            if (element.$<tagUUID> == tag) {
              return clamp_duration(element.currentTime);
            }
          }

          return 0.0;
        }
      });
  }

  // Fair Music Browser v2: reports the page's own playback (DESIGN 3.2, 4.2) as
  // { "fairPlayback": "playing" | "played" | "ended" }. "playing" when media starts being
  // audible, "played" once after 10 s of audible playback outside a player ad, "ended" when
  // such a song ends. Elements are watched from their first "play" (or `play()` call, which
  // also covers detached and shadow-DOM media).
  const watchHost = window === window.top &&
    /^(?:(?:www|m|music)\.)?youtube\.com$/.test(location.hostname);
  // The same player embedded in another page (search results, articles) plays the same videos,
  // so it is reported like a watch page and kept from that video's watch page. An embed can load
  // its videos by API, so its address need not name the video that plays.
  const embedHost = window !== window.top &&
    /^(?:(?:www|m)\.)?youtube(?:-nocookie)?\.com$/.test(location.hostname) &&
    /^\/embed(?:\/|$)/.test(location.pathname);
  const playerHost = watchHost || embedHost;
  // Off when the user turned "Block ads" off (`PlaylistScriptHandler.userScriptKeepingAds`). An ad
  // is still never counted or kept as the song.
  const removesAds = $<removesAds>;

  function watchID() {
    return watchHost && location.pathname === '/watch'
      ? new URLSearchParams(location.search).get('v') : null;
  }

  // The video that `media` plays: the watch page's, or the embedded player's own.
  function playerVideoID(media) {
    if (!embedHost) return watchID();
    const id = location.pathname.slice('/embed/'.length);
    // "/embed" alone (a player that loads videos by API) has no video in its address.
    if (/^[\w-]{11}$/.test(id)) return id;
    return mediaHints(media, true).data?.video_id ?? null;
  }

  // Optional page hints only. Playback, Media Session and saving must still
  // work with a plain media element and no recognizable player or ad markup.
  function mediaHints(media, readMetadata = false) {
    const hints = {};
    try {
      for (let parent = media.parentElement; parent; parent = parent.parentElement) {
        if (/\bad[-_](?:showing|interrupting|playing)\b/i.test(parent.className)) hints.ad = parent;
        if (playerHost && typeof parent.getVideoData === 'function') {
          hints.player = parent;
          if (readMetadata) {
            const { video_id, title, author } = parent.getVideoData() ?? {};
            if (typeof video_id === 'string' && /^[\w-]{11}$/.test(video_id) && typeof title === 'string') {
              hints.data = { video_id, title, author: typeof author === 'string' ? author : '' };
            }
          }
          break;
        }
      }
    } catch { /* Page APIs may change independently of WebKit. */ }
    return hints;
  }

  function isAudible(node) {
    return !node.muted && node.volume > 0;
  }

  let updateMarkedBreak;

  function setupPlaybackReporter() {
    const playedReportSeconds = 10;
    const watched = new WeakMap();

    // Media Session belongs to the document, not the current media element.
    // A SPA can replace the element or URL before updating its credits.
    let current, previous;
    function observeCredits(id) {
      const session = navigator.mediaSession?.metadata;
      if (current?.id !== id) {
        previous = current;
        current = { id };
      }
      current.title = session?.title;
      current.artist = session?.artist;
      current.page = document.title;
    }

    // Read metadata when the song has played, not when a SPA preloads its URL.
    function watchInfo(node, id, data) {
      const stale = previous && previous.title === current.title && previous.artist === current.artist;
      const session = stale ? null : current;
      const page = previous?.page === current.page ? '' : current.page;
      const credit = queueCredits.get(id);
      // An embedded player's song is kept from its watch page.
      const pageSrc = embedHost ? `https://m.youtube.com/watch?v=${id}` : location.href;
      const title = String(credit?.title || session?.title || data?.title || page || '')
        .replace(/\s*[-–] YouTube(?: Music)?$/i, '').trim();
      const artist = String(credit?.artist || session?.artist || data?.author || '').replace(/ - Topic$/, '').trim();
      if (!title || /^YouTube(?: Music)?$/i.test(title)) return null;
      // A hyphen alone doesn't say which side is the artist. Preserve the
      // published credit and only remove an exact duplicate from the title.
      let song = title;
      if (artist && title.startsWith(artist + ' - ')) song = title.slice(artist.length + 3);
      else if (artist && title.endsWith(' - ' + artist)) song = title.slice(0, -artist.length - 3);
      tagNode(node);
      return {
        hasQueueCredit: !!credit,
        name: artist ? `${song} – ${artist}` : title,
        src: node.currentSrc || node.src, pageSrc, pageTitle: title,
        duration: clamp_duration(node.duration), mimeType: isVideoNode(node) ? 'video' : 'audio',
        detected: true, tagId: node.$<tagUUID>, invisible: false
      };
    }

    function postPlayback(event, node, state, info = {}) {
      $(function() {
        $.postNativeMessage('$<message_handler>', {
          "securityToken": SECURITY_TOKEN,
          ...info,
          "fairPlayback": event,
          "isProtected": state.isProtected || !!(node.mediaKeys || node.webkitKeys),
          "isUserStarted": navigator.userActivation ? navigator.userActivation.hasBeenActive : true,
          "isAudible": isAudible(node),
          "playedSeconds": state.seconds,
          "mediaSrc": node.currentSrc || node.src || ""
        });
      })();
    }

    function watch(node) {
      if (!node || watched.has(node)) {
        return;
      }
      let state = { seconds: 0, lastTime: null, reported: false, isProtected: false, isSounding: false };
      watched.set(node, state);

      function updateSounding() {
        let isSounding = !node.paused && isAudible(node);
        if (isSounding && !state.isSounding) {
          postPlayback("playing", node, state);
        }
        state.isSounding = isSounding;
      }

      updateSounding();
      node.addEventListener('playing', updateSounding);
      node.addEventListener('volumechange', updateSounding);
      node.addEventListener('pause', () => {
        state.isSounding = false;
        state.lastTime = null;
      });
      node.addEventListener('seeked', () => {
        state.lastTime = node.currentTime;
      });
      node.addEventListener('loadstart', () => {
        state.seconds = 0;
        state.lastTime = null;
        state.reported = false;
        state.isProtected = false;
        // A new source starts sounding anew, so the browser hears which media plays.
        state.isSounding = false;
      });
      // Assigning src reports a candidate before its duration is known. Refresh
      // the same direct source once WebKit has the content metadata.
      node.addEventListener('loadedmetadata', () => {
        if (!watchID() && node.src && node.currentSrc === node.src && !mediaHints(node).ad &&
            Number.isFinite(node.duration) && node.duration > 0) {
          notifyNode(node, isVideoNode(node) ? 'video' : 'audio', true, false);
        }
      });
      node.addEventListener('encrypted', () => {
        state.isProtected = true;
      });
      node.addEventListener('webkitneedkey', () => {
        state.isProtected = true;
      });
      node.addEventListener('timeupdate', () => {
        let now = node.currentTime;
        const id = playerVideoID(node);
        const source = node.currentSrc || node.src;
        // A SPA can leave the watch route while its player keeps the same song
        // (YouTube Music's mini player). That is not a new song to count.
        const changed = (id !== null && id !== state.id) || source !== state.source;
        const { ad: inAd, data } = mediaHints(node, id && (changed || !state.reported));
        // A late or removed marker need not coincide with another playing
        // event, and a replaced parent can leave the observer behind.
        updateMarkedBreak?.(node, inAd);
        if (changed || inAd) {
          state.id = id;
          state.source = source;
          state.seconds = 0;
          state.lastTime = null;
          state.reported = false;
          if (inAd) return;
        }
        if (node.paused || node.seeking || !isAudible(node)) {
          state.lastTime = now;
          return;
        }
        // History may advance before the playing media. Never transfer that
        // interval to the successor, even when both use the same blob URL.
        if (id && !state.reported) {
          if (data && data.video_id !== id) {
            state.seconds = 0;
            state.lastTime = null;
            return;
          }
          observeCredits(id);
        }
        if (state.lastTime !== null) {
          let delta = now - state.lastTime;
          // A jump (seek, new source) isn't playback.
          if (delta > 0 && delta < 2) {
            state.seconds += delta;
          }
        }
        state.lastTime = now;
        if (!state.reported && state.seconds >= playedReportSeconds) {
          const info = id ? watchInfo(node, id, data) : {};
          if (!info) return;
          state.reported = true;
          postPlayback("played", node, state, info);
        }
      });
      node.addEventListener('ended', () => {
        state.isSounding = false;
        state.lastTime = null;
        if (state.reported) {
          postPlayback("ended", node, state);
        }
      });
    }

    // Media events don't bubble, but they do reach a capturing listener on the window.
    window.addEventListener('play', (event) => {
      if (event.target instanceof HTMLMediaElement) {
        watch(event.target);
      }
    }, true);

    // Native autoplay and restored pages can miss the original play event.
    window.addEventListener('playing', event => {
      if (event.target instanceof HTMLMediaElement) watch(event.target);
    }, true);

    let play = HTMLMediaElement.prototype.play;
    HTMLMediaElement.prototype.play = $(function() {
      watch(this);
      const started = play.call(this);
      started?.catch?.(error => { if (error?.name === 'NotAllowedError') refusedMedia = this; });
      return started;
    });
  }

  // A page brought back is held silent, so the song it starts by itself is refused.
  // Some sites then lay a hint over the page that the next touch closes. WebKit often
  // looks for what was tapped while the hint is still up and sends no click (Safari
  // too): the first press of Play does nothing. If a tap after a refusal uncovers
  // something and no click comes, what it uncovered gets the click.
  let refusedMedia = null;
  function setupFirstTapAfterRefusal() {
    // Longer than iOS waits for a second tap before it sends a click.
    const clickWait = 500;
    const longestTap = 500, farthestTap = 10;
    let tap = null;
    window.addEventListener('touchstart', event => {
      const touch = event.touches[0];
      tap = refusedMedia && event.touches.length === 1
        ? { node: event.composedPath()[0], x: touch.clientX, y: touch.clientY, time: event.timeStamp }
        : null;
    }, { capture: true, passive: true });
    window.addEventListener('touchcancel', () => { tap = null; }, { capture: true, passive: true });
    window.addEventListener('click', () => { tap = refusedMedia = null; }, true);
    window.addEventListener('touchend', event => {
      const ended = tap, touch = event.changedTouches[0];
      if (!ended) return;
      if (event.timeStamp - ended.time > longestTap
          || Math.hypot(touch.clientX - ended.x, touch.clientY - ended.y) > farthestTap) {
        tap = null;
        return;
      }
      setTimeout(() => {
        // The click came, or another touch did.
        if (tap !== ended) return;
        const media = refusedMedia;
        tap = refusedMedia = null;
        // The page handled the touch itself, or its song plays.
        if (event.defaultPrevented || !media?.paused) return;
        const node = document.elementFromPoint(ended.x, ended.y);
        if (!node || node === ended.node) return;
        node.dispatchEvent(new MouseEvent('click', {
          bubbles: true, cancelable: true, composed: true, view: window,
          clientX: ended.x, clientY: ended.y,
        }));
      }, clickWait);
    }, { capture: true, passive: true });
  }

  // MARK: -----------------------------

  // Music can publish a compilation as the channel in both Media Session
  // and player data. Only the queue pairs the performer with the watch ID.
  let queueCredits = new Map();
  function readQueueCredits(contents) {
    const credits = new Map();
    function text(field) {
      const runs = field?.runs;
      return Array.isArray(runs) && runs.every(run => typeof run?.text === 'string')
        ? runs.map(run => run.text).join('').trim() : '';
    }
    function visit(item) {
      if (!item || typeof item !== 'object') return;
      if (typeof item.videoId === 'string' && item.shortBylineText) {
        const title = text(item.title), artist = text(item.shortBylineText);
        if (title && artist) credits.set(item.videoId, { title, artist });
        return;
      }
      Object.values(item).forEach(visit);
    }
    visit(contents);
    if (!credits.size) return;
    // A second response can contain only upcoming rows. Retain just the
    // playing row from the old queue, not a history of previous listens.
    const id = watchID();
    if (!credits.has(id) && queueCredits.has(id)) credits.set(id, queueCredits.get(id));
    queueCredits = credits;
  }

  // Discard only ad schedules on a recognized player response. By the first
  // media event WebKit may already have published the ad as Now Playing.
  function setupPlayerResponses() {
    const music = location.hostname === 'music.youtube.com';
    function filter(value) {
      try {
        if (music && value?.contents) readQueueCredits(value.contents);
        if (!removesAds) return value;
        const player = value?.playerResponse ?? value;
        if (!player?.videoDetails?.videoId || !player.playabilityStatus) return value;
        const keys = Object.keys(player).filter(key =>
          /^(?:playerAds?|ad(?:Placements?|Slots?|Breaks?|BreakHeartbeatParams?))$/i.test(key));
        if (!keys.length) return value;
        const content = { ...player };
        for (const key of keys) delete content[key];
        return player === value ? content : { ...value, playerResponse: content };
      } catch {
        return value;
      }
    }

    // Mobile navigation parses player data from text as well as Response.json.
    // Let the original decoder own parsing, exceptions and body consumption.
    const parse = JSON.parse;
    JSON.parse = function(text, reviver) {
      const value = parse.apply(this, arguments);
      return !reviver && typeof text === 'string' &&
        (text.includes('"videoDetails"') || (music && text.includes('"shortBylineText"'))) ? filter(value) : value;
    };
    const json = Response.prototype.json;
    Response.prototype.json = function() {
      const result = json.apply(this, arguments);
      return this.url?.startsWith(location.origin + '/youtubei/') ? result.then(filter) : result;
    };

    // The first watch page may use an inline assignment instead of a request. An empty value can
    // come first, so every assignment is filtered.
    if (!Object.getOwnPropertyDescriptor(window, 'ytInitialPlayerResponse')) {
      let response;
      Object.defineProperty(window, 'ytInitialPlayerResponse', {
        configurable: true,
        enumerable: true,
        get() { return response; },
        set(value) { response = filter(value); },
      });
    }
  }

  // WebKit can lose the connection while the mobile site has already cued a
  // new URL. Keep its original promise alive for one read-only transport retry.
  function setupWatchRetry() {
    // Music requests player and queue data in parallel. Only a newer read of
    // the same kind supersedes the outstanding one.
    const latest = new Map();
    const fetch = window.fetch;
    if (typeof fetch !== 'function' || typeof Request !== 'function') return;
    window.fetch = function(input, options) {
      let retry, endpoint;
      try {
        const url = new URL(input instanceof Request ? input.url : input, location.href);
        const method = (options?.method || input?.method || 'GET').toUpperCase();
        endpoint = url.pathname;
        const allowed = endpoint === '/youtubei/v1/get_watch' || (location.hostname === 'music.youtube.com' &&
          (endpoint === '/youtubei/v1/next' || endpoint === '/youtubei/v1/player'));
        if (url.origin === location.origin && method === 'POST' && allowed &&
            !(options?.body instanceof ReadableStream)) {
          // Snapshot the exact URL, method, headers, body and abort signal.
          // Reusing a mutable options object could replay a different request.
          retry = new Request(input instanceof Request ? input.clone() : url, options);
        }
      } catch {
        return fetch.apply(this, arguments);
      }
      if (!retry) return fetch.apply(this, arguments);
      const current = Symbol();
      latest.set(endpoint, current);
      // The site commits history in the same turn as the request.
      let route;
      queueMicrotask(() => { route = location.href; });
      const active = () => latest.get(endpoint) === current && !retry.signal.aborted && location.href === route;
      return fetch.apply(this, arguments).catch(async error => {
        if (!active() || error?.name !== 'TypeError' || error.message !== 'Load failed') throw error;
        await new Promise(resolve => setTimeout(resolve, 400));
        if (!active()) throw error;
        return fetch.call(this, retry);
      });
    };
  }

  // The ad fallback is optional and confined to the active media's own marked
  // break: mute it and seek it to its end, never a page-wide Skip or a class list.
  // Feed promotions are left to the content blocker.
  function setupWatchPromotions() {
    const external = /^(?:youtube|vnd.youtube|youtubemusic|intent):$/i;
    document.addEventListener('click', event => {
      if (external.test(event.target.closest?.('a[href]')?.protocol)) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    }, true);
    if (!removesAds) return;
    const breaks = new WeakMap();
    updateMarkedBreak = (media, ad) => {
      if (!!ad !== breaks.has(media)) skip(media, ad);
    };
    function skip(media, ad = mediaHints(media).ad) {
      const state = breaks.get(media);
      if (!ad) {
        if (!state) return;
        state.observer?.disconnect();
        if (!state.muted) media.muted = false;
        breaks.delete(media);
        return;
      }
      if (!state) {
        const observer = typeof MutationObserver === 'function' ? new MutationObserver(() => skip(media)) : null;
        observer?.observe(ad, {childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'disabled']});
        breaks.set(media, { muted: media.muted, observer });
        media.muted = true;
      }
      if (media.readyState > 0 && !media.seeking && !media.ended &&
          Number.isFinite(media.duration) && media.currentTime < media.duration) {
        media.currentTime = media.duration;
      }
    }
    for (const event of ['loadedmetadata', 'playing', 'durationchange', 'ended']) {
      document.addEventListener(event, ({target}) => { if (target instanceof HTMLMediaElement) skip(target); }, true);
    }
  }

  function setupWatchPage() {
    let active;
    // Use the media that actually played, not a selector, queue item or preview.
    // Leave the site's own track commands alone if no queue API is available.
    function useAudiblePlayer({target: video}) {
      const id = video instanceof HTMLMediaElement ? playerVideoID(video) : null;
      if (!(video instanceof HTMLMediaElement) || !id || video.paused || !isAudible(video) || mediaHints(video).ad) return;
      active = video;
      const session = navigator.mediaSession;
      if (!session?.setActionHandler) return;
      const actions = { play: () => video.play()?.catch(() => {}), pause: () => video.pause() };
      const { player } = mediaHints(video);
      if (typeof player?.nextVideo === 'function') actions.nexttrack = () => player.nextVideo();
      if (typeof player?.previousVideo === 'function') actions.previoustrack = () => player.previousVideo();
      for (const [name, perform] of Object.entries(actions)) {
        try {
          session.setActionHandler(name, () => {
            if (active === video && playerVideoID(video) === id && !mediaHints(video).ad) perform();
          });
        } catch { /* WebKit may not expose all transport actions. */ }
      }
    }
    document.addEventListener('playing', useAudiblePlayer, true);
    // Muted feed previews on the mobile home and search lists don't play. A
    // chosen song inherits the preview's offset, and that first seek can stall
    // WebKit for seconds, before or after the user has touched the page.
    if (location.hostname === 'm.youtube.com') {
      document.addEventListener('playing', ({ target, isTrusted }) => {
        if (isTrusted && target instanceof HTMLVideoElement && target.muted &&
            (location.pathname === '/' || location.pathname === '/results')) target.pause();
      }, true);
    }
    document.addEventListener('volumechange', useAudiblePlayer, true);
  }

  // Fair Music Browser: a tap on something whose own target is one video's watch page (a link, or
  // a result that names the page as its address) opens that page, as a link does, instead of a
  // player overlaid on the page. The watch page handles the video's ads; a player embedded in
  // another page can only mute them. Anything else, or anything unexpected, is left to the page.
  function setupWatchLinks() {
    if (window !== window.top || playerHost) return;
    function videoID(value) {
      if (typeof value !== 'string' || !/^https?:\/\/[^/]*youtu/i.test(value)) return null;
      try {
        const url = new URL(value);
        const host = url.hostname.replace(/^(?:www|m|music)\./, '');
        const id = host === 'youtube.com' && url.pathname === '/watch' ? url.searchParams.get('v')
          : host === 'youtu.be' ? url.pathname.slice(1) : null;
        return /^[\w-]{11}$/.test(id ?? '') ? id : null;
      } catch {
        return null;
      }
    }
    window.addEventListener('click', event => {
      try {
        if (!event.isTrusted || event.button !== 0 || event.metaKey || event.ctrlKey ||
            event.shiftKey || event.altKey) return;
        // The nearest element that names a target decides: the tapped one or a close ancestor.
        for (let node = event.target, depth = 0; node instanceof Element && depth < 6;
             node = node.parentElement, depth++) {
          const targets = new Map();
          for (const value of [node.href, ...[...node.attributes].map(({value}) => value)]) {
            const id = videoID(typeof value === 'string' ? value : null);
            if (id && !targets.has(id)) targets.set(id, value);
          }
          if (!targets.size) {
            // A link to anywhere else is the page's own.
            if (node.hasAttribute('href')) return;
            continue;
          }
          // One video only: a card that leads to several is left to the page.
          for (const link of node.querySelectorAll('a[href]')) {
            const id = videoID(link.href);
            if (id && !targets.has(id)) targets.set(id, link.href);
          }
          if (targets.size !== 1) return;
          event.preventDefault();
          event.stopImmediatePropagation();
          location.assign([...targets.values()][0]);
          return;
        }
      } catch { /* The page's own handling. */ }
    }, true);
  }

  // Fair Music Browser: a page that starts its song muted (it may not start sound without a tap)
  // is heard from the user's first unmute, however long it played muted. That unmute starts the
  // song where the page started it (0:00, unless the page itself began later), as pressing play
  // would. Not after a seek, with a start time in the address, on a live stream, on a feed's
  // preview (a player site's page other than a watch page), or for media that was ever audible.
  // The song goes back before it is heard, so the first position the Lock Screen gets for it is
  // the start: WebKit passes on a later jump of under 5 s only together with another change.
  function setupStartOnFirstUnmute() {
    const started = new WeakMap();
    const onFeed = () => playerHost && !watchID();
    const hasStartTime = () => /[?&#](?:t|start|time_continue)=/.test(location.href);
    document.addEventListener('loadstart', ({target}) => started.delete(target), true);
    document.addEventListener('playing', ({target}) => {
      if (target instanceof HTMLMediaElement && !started.has(target)) {
        started.set(target, { canRewind: !isAudible(target), from: target.currentTime });
      }
    }, true);
    document.addEventListener('seeking', ({target}) => {
      const state = started.get(target);
      if (state) state.canRewind = false;
    }, true);
    // Where the first time `media` is heard starts its song, or null to carry on (asked once).
    function startWhenHeard(media) {
      const state = started.get(media);
      if (!state) return null;
      const rewind = state.canRewind && media.currentTime > state.from &&
        Number.isFinite(media.duration) && !onFeed() && !hasStartTime();
      state.canRewind = false;
      return rewind ? state.from : null;
    }
    // The page unmutes: rewind first, then unmute.
    const muted = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'muted');
    if (muted?.set && muted.configurable) {
      Object.defineProperty(HTMLMediaElement.prototype, 'muted', { ...muted, set(value) {
        try {
          const start = !value && this.muted && this.volume > 0 ? startWhenHeard(this) : null;
          if (start !== null) this.currentTime = start;
        } catch { /* Unmute as usual. */ }
        muted.set.call(this, value);
      } });
    }
    // Heard another way (the volume, the media's own controls).
    document.addEventListener('volumechange', ({target}) => {
      const start = isAudible(target) ? startWhenHeard(target) : null;
      if (start !== null) target.currentTime = start;
    }, true);
  }

  // The lock screen and Control Center show ±seconds instead of Previous/Next
  // when a page offers both. A music browser prefers the track buttons, so
  // seek handlers only apply while no track handler is set. Any site.
  function preferTrackButtons() {
    // Pages call the prototype method; an own property on the instance is
    // bypassed or reset by some sites.
    const proto = typeof MediaSession === 'function' ? MediaSession.prototype : null;
    const set = proto?.setActionHandler;
    if (typeof set !== 'function') return;
    const tracks = new Set();
    const seeks = new Map();
    proto.setActionHandler = function(action, handler) {
      if (action === 'seekforward' || action === 'seekbackward') {
        if (handler) seeks.set(action, handler); else seeks.delete(action);
        return set.call(this, action, tracks.size ? null : handler);
      }
      const result = set.apply(this, arguments);
      if (action === 'nexttrack' || action === 'previoustrack') {
        if (handler) tracks.add(action); else tracks.delete(action);
        for (const [seek, seekHandler] of seeks) set.call(this, seek, tracks.size ? null : seekHandler);
      }
      return result;
    };
  }

  setupLongPress();
  setupDetector();
  setupTagNode();
  setupPlaybackReporter();
  try { preferTrackButtons(); } catch { /* Media Session is optional. */ }
  try { setupWatchLinks(); } catch { /* The page's own handling. */ }
  try { setupStartOnFirstUnmute(); } catch { /* Playback is unchanged. */ }
  try { setupFirstTapAfterRefusal(); } catch { /* The page's own handling. */ }
  if (playerHost) {
    // Run the standards-based reporter first. A read-only page hook or missing
    // API must not disable playback, saving or the other optional features.
    const features = [setupWatchPage, setupWatchPromotions];
    // An embedded player keeps its own player data: without its ad schedule it can wait
    // for a break that never comes and never load the song. Its marked breaks are muted
    // and skipped instead.
    if (!embedHost && location.hostname !== 'www.youtube.com') {
      features.push(setupPlayerResponses, setupWatchRetry);
    }
    for (const setup of features) {
      try { setup(); } catch { /* Keep the page's native behavior. */ }
    }
  }
});
