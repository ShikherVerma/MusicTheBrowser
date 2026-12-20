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

  function watchID() {
    return watchHost && location.pathname === '/watch'
      ? new URLSearchParams(location.search).get('v') : null;
  }

  function setupPlaybackReporter() {
    const playedReportSeconds = 10;
    const watched = new WeakMap();

    function isAudible(node) {
      return !node.muted && node.volume > 0;
    }

    function isAdShowing() {
      return !!document.querySelector('.ad-showing, .ad-interrupting, .ytp-ad-player-overlay, .ytm-ad-player-overlay, ytm-player-ads-renderer .ad-showing');
    }

    // Read metadata when the song has played, not when a SPA preloads its URL.
    function watchInfo(node, id) {
      const player = document.getElementById('movie_player');
      if (player && !player.contains(node)) return null;
      const data = player?.getVideoData?.();
      if (data?.video_id && data.video_id !== id) return null;
      const session = navigator.mediaSession?.metadata;
      const title = (data?.title || session?.title || document.title)
        .replace(/\s*[-–] YouTube(?: Music)?$/i, '').trim();
      const artist = (data?.author || session?.artist || '').replace(/ - Topic$/, '').trim();
      if (!title || /^YouTube(?: Music)?$/i.test(title)) return null;
      tagNode(node);
      return {
        name: artist && !title.includes(' - ') ? `${title} – ${artist}` : title,
        src: node.currentSrc || node.src, pageSrc: location.href, pageTitle: title,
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
          "playedSeconds": state.seconds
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
      });
      node.addEventListener('encrypted', () => {
        state.isProtected = true;
      });
      node.addEventListener('webkitneedkey', () => {
        state.isProtected = true;
      });
      node.addEventListener('timeupdate', () => {
        let now = node.currentTime;
        const id = watchID();
        const source = node.currentSrc || node.src;
        if (id !== state.id || source !== state.source || isAdShowing()) {
          state.id = id;
          state.source = source;
          state.seconds = 0;
          state.lastTime = null;
          state.reported = false;
          if (isAdShowing()) return;
        }
        if (node.paused || node.seeking || !isAudible(node)) {
          state.lastTime = now;
          return;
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
          const info = id ? watchInfo(node, id) : {};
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
      return play.call(this);
    });
  }

  // MARK: -----------------------------

  // Discard only ad schedules on a recognized player response. By the first
  // media event WebKit may already have published the ad as Now Playing.
  function setupPlayerAdFilter() {
    if (!['youtube.com', 'm.youtube.com', 'music.youtube.com'].includes(location.hostname)) return;
    function filter(value) {
      try {
        const player = value?.playerResponse ?? value;
        if (!player?.videoDetails?.videoId || !player.playabilityStatus) return value;
        const keys = ['adPlacements', 'adSlots', 'playerAds', 'adBreaks', 'adBreakHeartbeatParams']
          .filter(key => Object.hasOwn(player, key));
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
      return !reviver && typeof text === 'string' && text.includes('"videoDetails"') ? filter(value) : value;
    };
    const json = Response.prototype.json;
    Response.prototype.json = function() {
      const result = json.apply(this, arguments);
      return this.url.startsWith(location.origin + '/youtubei/v1/player') ? result.then(filter) : result;
    };

    // The first watch page may use an inline assignment instead of a request.
    if (!Object.getOwnPropertyDescriptor(window, 'ytInitialPlayerResponse')) {
      Object.defineProperty(window, 'ytInitialPlayerResponse', {
        configurable: true,
        set(value) {
          Object.defineProperty(window, 'ytInitialPlayerResponse', {
            value: filter(value), writable: true, enumerable: true, configurable: true,
          });
        },
      });
    }
  }

  // WebKit can lose the connection while the mobile site has already cued a
  // new URL. Keep its original promise alive for one read-only transport retry.
  let watchRequest;
  function setupWatchRetry() {
    if (!['youtube.com', 'm.youtube.com', 'music.youtube.com'].includes(location.hostname)) return;
    const fetch = window.fetch;
    window.fetch = function(input, options) {
      let url, retry;
      try {
        url = new URL(input instanceof Request ? input.url : input, location.href);
        const method = (options?.method || input?.method || 'GET').toUpperCase();
        const page = method === 'GET' && url.pathname === '/watch';
        const api = method === 'POST' && /^\/youtubei\/v1\/(?:get_watch|player|next)$/.test(url.pathname);
        if (url.origin === location.origin && (page || api) && !(options?.body instanceof ReadableStream)) {
          // Snapshot the exact URL, method, headers, body and abort signal.
          // Reusing a mutable options object could replay a different request.
          retry = new Request(input instanceof Request ? input.clone() : url, options);
        }
      } catch {
        return fetch.apply(this, arguments);
      }
      if (!retry) return fetch.apply(this, arguments);
      const mobileWatch = url.pathname === '/youtubei/v1/get_watch';
      const request = {};
      if (mobileWatch) watchRequest = request;
      // The site commits history in the same turn as the request.
      queueMicrotask(() => { request.route = location.href; });
      const active = () => !retry.signal.aborted && location.href === request.route &&
        (!mobileWatch || watchRequest === request);
      return fetch.apply(this, arguments).catch(async error => {
        if (!active() || error?.name !== 'TypeError' || error.message !== 'Load failed') throw error;
        await new Promise(resolve => setTimeout(resolve, 400));
        if (!active()) throw error;
        return fetch.call(this, retry);
      }).then(response => {
        if (watchRequest === request && response.ok) watchRequest = null;
        return response;
      });
    };
  }

  function setupWatchPage() {
    if (!watchHost) return;
    setupPlayerAdFilter();
    setupWatchRetry();
    const style = document.createElement('style');
    style.textContent = `
      ytm-open-app-button-renderer, ytm-app-promo-renderer, ytm-promoted-sparkles-web-renderer,
      ytm-ad-slot-renderer, ytd-ad-slot-renderer, ytm-companion-ad-renderer,
      ytm-promoted-video-renderer, ytm-mealbar-promo-renderer, ytmusic-mealbar-promo-renderer,
      .mobile-topbar-header .open-app-button, .ytmOpenAppButtonHost,
      ytm-topbar-menu-button-renderer:has([aria-label="Open App" i]),
      [aria-label="Open App" i], [aria-label="Open in app" i], ytm-open-app-button,
      .mobile-topbar-header a[href^="vnd.youtube:"], ytm-app-promo-box-renderer,
      .ytp-ad-overlay-container, .ytp-ad-image-overlay, #masthead-ad {display:none!important}`;
    function installStyle() { (document.head || document.documentElement).appendChild(style); }
    if (document.documentElement) installStyle();
    else document.addEventListener('DOMContentLoaded', installStyle, {once: true});

    // The mobile header also renders the promotion as an unlabelled button.
    function hideAppPrompt() {
      for (const button of document.querySelectorAll('header button, header a, ytm-mobile-topbar-renderer button, ytm-mobile-topbar-renderer a, .mobile-topbar-header button')) {
        if (/^open (?:in )?app$/i.test(button.textContent.trim())) {
          button.style.setProperty('display', 'none', 'important');
        }
      }
    }
    document.addEventListener('DOMContentLoaded', hideAppPrompt, {once: true});
    document.addEventListener('playing', hideAppPrompt, true);
    document.addEventListener('yt-navigate-finish', hideAppPrompt);

    // Shields handles requests. If a player still enters an ad break, prefer
    // its own skip control and only seek the ad inside the marked player.
    const skipSelector = [
      '.ytp-skip-ad-button', '.ytp-ad-skip-button-modern', '.ytp-ad-skip-button',
      '.ytp-ad-skip-button-container button', 'ytm-skip-ad-button-renderer button',
      '.ytp-ad-player-overlay button[aria-label="Skip" i]',
      'ytm-player-ads-renderer button[aria-label="Skip" i]',
      'button[aria-label="Skip ad" i]', '.ad-skip-button',
    ].join(',');
    let skipTimer;
    let mutedAd;
    function skipAd() {
      clearTimeout(skipTimer);
      const player = document.querySelector('.html5-video-player.ad-showing, .html5-video-player.ad-interrupting, #movie_player.ad-showing, #movie_player.ad-interrupting');
      if (!player && mutedAd) {
        mutedAd.muted = false;
        mutedAd = null;
      }
      const ad = player?.querySelector('video');
      if (ad && !ad.muted) {
        mutedAd = ad;
        ad.muted = true;
      }
      for (const skip of document.querySelectorAll(skipSelector)) {
        if (!skip.disabled && skip.getClientRects().length) {
          skip.click();
          return;
        }
      }
      if (!player) return;
      // A mobile break can stop before `playing`, or leave a static end card
      // with no further timeupdates. Keep looking while the break is marked.
      skipTimer = setTimeout(skipAd, 350);
      if (ad?.readyState > 0 && !ad.seeking && Number.isFinite(ad.duration) && ad.duration > 0 && !ad.ended) {
        ad.currentTime = ad.duration;
      }
    }
    for (const event of ['durationchange', 'loadedmetadata', 'playing', 'timeupdate', 'ended']) {
      document.addEventListener(event, skipAd, true);
    }

    // WebKit owns Now Playing for web audio. Route system controls to the
    // current watch player, not an AVPlayer or a video from a previous SPA page.
    function installWatchControls() {
      const session = navigator.mediaSession;
      if (!session?.setActionHandler || !watchID()) return;
      const actions = {
        play: (_, video) => video.play()?.catch(() => {}),
        pause: (_, video) => video.pause(),
        nexttrack: player => player.nextVideo?.(),
        previoustrack: player => player.previousVideo?.(),
      };
      for (const [name, perform] of Object.entries(actions)) {
        try {
          session.setActionHandler(name, () => {
            const player = document.getElementById('movie_player');
            const video = player?.querySelector('video');
            if (video && watchID() && !player.classList.contains('ad-showing')) perform(player, video);
          });
        } catch (error) {
          if (error.name !== 'NotSupportedError') throw error;
        }
      }
    }

    // On a failed mobile Mix switch the URL advances but the player stays
    // cued on the previous ID with no media. Retry only that empty transition;
    // an ordinary pause or a track with decoded metadata is not a failure.
    let lastPlayingID;
    let wasAudible = false;
    let recoveryTimer;
    // Restore sound only on the immediate retry of a previously audible Mix.
    // Keep the marker on this one history entry and remove it before page code runs.
    let resume = history.state?.fairRetry;
    if (resume) {
      const { fairRetry, ...state } = history.state;
      history.replaceState(state, '');
    }
    document.addEventListener('playing', event => {
      const player = document.getElementById('movie_player');
      if (!player?.contains(event.target) || player.classList.contains('ad-showing')) return;
      lastPlayingID = player.getVideoData?.()?.video_id || watchID();
      installWatchControls();
      if (resume?.id === lastPlayingID && resume?.until > Date.now()) {
        resume = null;
        player.unMute?.();
        event.target.muted = false;
      }
      wasAudible = !event.target.muted && event.target.volume > 0;
    }, true);
    document.addEventListener('volumechange', event => {
      const player = document.getElementById('movie_player');
      const video = event.target;
      if (!player?.contains(video) || video.paused || video.readyState < 2 ||
          player.classList.contains('ad-showing') || watchID() !== lastPlayingID) return;
      wasAudible = !video.muted && video.volume > 0;
    }, true);
    function retryEmptyTransition(previous, allowBufferRetry) {
      // Don't race an in-flight get_watch or undo a cancellation/HTTP error
      // by reloading that URL. A later navigation may still use the fallback.
      if (lastPlayingID !== previous || watchRequest?.route === location.href) return;
      const id = watchID();
      const player = document.getElementById('movie_player');
      const video = player?.querySelector('video');
      if (!id || id === previous || !video || video.readyState !== 0 || video.currentTime > 0 ||
          player.classList.contains('ad-showing')) return;
      const state = player.getPlayerState?.();
      const current = player.getVideoData?.()?.video_id;
      const staleCue = state === 5 && current === previous && video.paused;
      // A new ID can also be stuck buffering at zero without metadata. Give
      // it a longer grace period; never restart an already playing stream.
      if (state === 3 && current === id) {
        if (!allowBufferRetry) {
          // The first check already waited 500 ms. Keep the longer grace on
          // silent starts; an audible switch has already interrupted a song.
          const delay = wasAudible && !video.muted && video.volume > 0 ? 1000 : 3000;
          recoveryTimer = setTimeout(() => retryEmptyTransition(previous, true), delay);
          return;
        }
      } else if (!staleCue) return;
      lastPlayingID = null;
      // A same-URL row tap is ignored and loadVideoById leaves the mobile
      // controls detached. Reload the selected URL, retaining its list/index.
      if (wasAudible && !video.muted && video.volume > 0) {
        history.replaceState({ ...history.state, fairRetry: { id, until: Date.now() + 15000 } }, '');
      }
      location.reload();
    }
    function checkTransition() {
      const previous = lastPlayingID;
      if (!previous) return;
      clearTimeout(recoveryTimer);
      recoveryTimer = setTimeout(() => retryEmptyTransition(previous, false), 500);
    }
    document.addEventListener('emptied', checkTransition, true);
    document.addEventListener('waiting', checkTransition, true);
    document.addEventListener('yt-navigate-finish', checkTransition);

    document.addEventListener('click', event => {
      const link = event.target.closest?.('a[href]');
      if (link && /^(?:youtube|vnd.youtube|youtubemusic|intent):$/i.test(link.protocol)) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    }, true);
  }

  setupWatchPage();
  setupLongPress();
  setupDetector();
  setupTagNode();
  setupPlaybackReporter();
});
