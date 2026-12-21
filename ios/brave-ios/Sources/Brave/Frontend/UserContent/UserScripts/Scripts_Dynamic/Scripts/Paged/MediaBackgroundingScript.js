// Copyright (c) 2021 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

// The below is needed because the script may not be web-packed into a bundle so it may be missing the run-once code

window.__firefox__.includeOnce("MediaBackgrounding", function($) {
  var descriptor = Object.getOwnPropertyDescriptor(Document.prototype, "visibilityState");
  var visibilityStateGet = descriptor.get;
  var visibilityStateSet = descriptor.set;
  Object.defineProperty(Document.prototype, 'visibilityState', {
    enumerable: descriptor.enumerable,
    configurable: descriptor.configurable,
    get: $(function() {
        var result = visibilityStateGet.call(this);
        if (result != "visible") {
            return "visible";
        }
        return result;
    }),
    set: $(function(value) {
      visibilityStateSet.call(this, value);
    })
  });

  Object.defineProperty(HTMLVideoElement.prototype, 'userHitPause', {
    enumerable: false,
    configurable: false,
    writable: true,
    value: false
  });

  Object.defineProperty(HTMLVideoElement.prototype, 'pauseListener', {
    enumerable: false,
    configurable: false,
    writable: true,
    value: false
  });

  Object.defineProperty(HTMLVideoElement.prototype, 'presentationModeListener', {
    enumerable: false,
    configurable: false,
    writable: true,
    value: false
  });

  var pauseControl = HTMLVideoElement.prototype.pause;
  HTMLVideoElement.prototype.pause = $(function() {
    this.userHitPause = true;
    return pauseControl.call(this);
  });

  var playControl = HTMLVideoElement.prototype.play;
  HTMLVideoElement.prototype.play = $(function() {
    this.userHitPause = false;
    return playControl.call(this);
  });

  // Music Browser: one visibility listener on window in the capture phase, added before any
  // page script. Pages may stop visibilitychange propagation (YouTube Music does), which
  // swallowed per-element document listeners and left background video paused.
  let dispatchedVisibility = visibilityStateGet.call(document);
  const resumeWhenHidden = new Set();
  window.addEventListener("visibilitychange", $(function(e) {
    dispatchedVisibility = visibilityStateGet.call(document);
    if (dispatchedVisibility != "visible") {
      resumeWhenHidden.forEach(function(element) {
        if (!element.ended) {
          playControl.call(element);
        }
      });
    }
    resumeWhenHidden.clear();
  }), true);

  let addListeners = $(function(element) {
    // Music Browser: audio only, never a picture-in-picture video window.
    try {
      element.disablePictureInPicture = true;
      element.setAttribute('disablepictureinpicture', '');
    } catch (e) {}
    if (!element.pauseListener) {
      element.pauseListener = true;

      element.addEventListener("pause", $(function(e) {
        if (!element.userHitPause && visibilityStateGet.call(document) == "visible") {
          resumeWhenHidden.add(element);

          setTimeout($(function() {
            resumeWhenHidden.delete(element);
          }), 2000);
        } else {
          if (!element.userHitPause && dispatchedVisibility == "visible" && !element.ended) {
            playControl.call(element);
          }
        }
      }), false);
    }

    if (!element.presentationModeListener) {
        element.presentationModeListener = true;

        element.addEventListener('webkitpresentationmodechanged', $(function(e) {
          e.stopPropagation();
        }), true);
    }
  });

  const queue = [];
  let onMutation = $(function() {
    for (const mutations of queue) {
      mutations.addedNodes.forEach(function (node) {
        if (node.constructor.name == 'HTMLVideoElement') {
          addListeners(node);
        }
      });
    }
    queue.length = 0;
  });

  var observer = new MutationObserver($(function(mutations) {
    if (!queue.length) {
      // Debounce the mutation for performance
      // with setTimeout | requestIdleCallback | requestAnimationFrame
      // requestIdleCallback isn't available on iOS yet.
      requestAnimationFrame(onMutation);
    }
    queue.push(...mutations);
  }));

  document.querySelectorAll('video').forEach(addListeners);

  // Music Browser: the observer only sees videos added directly, not inside an added subtree.
  // Any video that starts playing gets the listeners too.
  window.addEventListener("play", $(function(e) {
    if (e.target instanceof HTMLVideoElement) {
      addListeners(e.target);
    }
  }), true);

  observer.observe(document, {
    childList: true,
    attributes: false,
    characterData: false,
    subtree: true,
    attributeOldValue: false,
    characterDataOldValue: false
  });
});
