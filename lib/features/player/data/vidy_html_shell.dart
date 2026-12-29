import 'dart:convert';

/// Provides the UserScript postMessage bridge (for direct vidy.st loading)
/// and fallback iframe HTML shell.
abstract final class VidyHtmlShell {
  static const String localBaseUrl = 'https://localhost/';

  /// Document-start guard blocking third-party scripts/iframes, popups,
  /// `/scripts/vidy.js`, and injected QR/phishing overlays via MutationObserver.
  static const String adGuardScript = r'''
(function () {
  if (window.__raczAdGuardInstalled) return;
  window.__raczAdGuardInstalled = true;

  try {
    Object.defineProperty(window, "open", {
      value: function () { return null; },
      writable: false,
      configurable: false
    });
  } catch (e) {
    window.open = function () { return null; };
  }

  if (typeof HTMLFormElement !== "undefined" && HTMLFormElement.prototype) {
    var origSubmit = HTMLFormElement.prototype.submit;
    HTMLFormElement.prototype.submit = function () {
      var target = (this.getAttribute("target") || "").toLowerCase();
      if (target === "_blank") {
        try { this.remove(); } catch (e) {}
        return;
      }
      return origSubmit.apply(this, arguments);
    };
  }

  function hostOf(rawUrl) {
    if (!rawUrl || typeof rawUrl !== "string") return "";
    try {
      return new URL(rawUrl, window.location.href).hostname.toLowerCase();
    } catch (e) {
      return "";
    }
  }

  function pathOf(rawUrl) {
    if (!rawUrl || typeof rawUrl !== "string") return "";
    try {
      return new URL(rawUrl, window.location.href).pathname.toLowerCase();
    } catch (e) {
      return "";
    }
  }

  function isAllowedHost(host) {
    return host === "vidy.st" ||
        host.endsWith(".vidy.st") ||
        host === "ddos-guard.net" ||
        host.endsWith(".ddos-guard.net") ||
        host === "localhost";
  }

  function isAllowedScriptNode(el) {
    if (!el || el.tagName !== "SCRIPT") return true;
    var id = (el.id || "").toLowerCase();
    if (id === "adpfton") return false;
    var src = el.getAttribute("src") || el.src || "";
    if (!src) {
      var txt = (el.textContent || "").toLowerCase();
      if (txt.indexOf("/nrone") !== -1 ||
          txt.indexOf("gurlleviter") !== -1 ||
          txt.indexOf("shown_at") !== -1) {
        return false;
      }
      return true;
    }
    var h = hostOf(src);
    var p = pathOf(src);
    if (!h || !isAllowedHost(h)) return false;
    if (p === "/scripts/vidy.js" || p.endsWith("/vidy.js")) return false;
    return true;
  }

  function isAllowedIframeNode(el) {
    if (!el || el.tagName !== "IFRAME") return true;
    var src = (el.getAttribute("src") || el.src || "").trim();
    if (!src || src.toLowerCase() === "about:blank") return false;
    var h = hostOf(src);
    return !!h && isAllowedHost(h);
  }

  function isSuspiciousOverlayNode(el) {
    if (!el || el.nodeType !== 1) return false;
    if (el.tagName === "SCRIPT") return !isAllowedScriptNode(el);
    if (el.tagName === "IFRAME") return !isAllowedIframeNode(el);

    var id = (el.id || "").toLowerCase();
    if (id === "__next" || el.hasAttribute("data-rht-toaster")) return false;
    if (el.tagName === "HTML" || el.tagName === "HEAD" || el.tagName === "BODY") {
      return false;
    }

    var cls = (typeof el.className === "string" ? el.className : "").toLowerCase();
    if (cls.indexOf("vidy-container") !== -1 ||
        cls.indexOf("vp-fullscreen-panel") !== -1 ||
        cls.indexOf("vidy-controls") !== -1) {
      return false;
    }

    if (el.querySelector &&
        (el.querySelector("video") ||
         el.querySelector("#__next") ||
         el.querySelector(".vidy-container") ||
         el.querySelector(".vp-fullscreen-panel"))) {
      return false;
    }

    var nextRoot = document.getElementById("__next");
    var vc = document.querySelector(".vidy-container");
    var outsideNext = nextRoot ? !nextRoot.contains(el) : (vc ? !vc.contains(el) : true);
    var st = null;
    try { st = window.getComputedStyle(el); } catch (e) {}
    var pos = st ? st.position : "";
    var z = st ? (parseInt(st.zIndex, 10) || 0) : 0;
    var txt = (el.innerText || el.textContent || "").toLowerCase();
    var hasClickFixText =
        /not a robot|verify you are human|check you'?re not|scan.*qr|qr.*scan|win\s*\+\s*r|ctrl\s*\+\s*v|powershell|gurlleviter/.test(txt);

    if (outsideNext && (pos === "fixed" || pos === "absolute" || z >= 50 || hasClickFixText)) {
      return true;
    }

    if ((pos === "fixed" || pos === "absolute") && z >= 2000 && hasClickFixText) {
      return true;
    }

    return false;
  }

  function sanitizeSubtree(root) {
    if (!root || root.nodeType !== 1) return;
    if (isSuspiciousOverlayNode(root)) {
      try { root.remove(); } catch (e) {}
      return;
    }
    if (!root.querySelectorAll) return;
    var nodes = root.querySelectorAll("script, iframe, div, section, aside");
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i];
      if (!n.isConnected) continue;
      if (isSuspiciousOverlayNode(n)) {
        try {
          if (n.tagName === "SCRIPT") {
            n.type = "javascript/blocked";
            n.removeAttribute("src");
          }
          n.remove();
        } catch (e) {}
      }
    }
  }

  function guardInsertedNode(node) {
    if (!node || node.nodeType !== 1) return true;
    if (node.tagName === "SCRIPT" && !isAllowedScriptNode(node)) {
      try {
        node.type = "javascript/blocked";
        node.removeAttribute("src");
      } catch (e) {}
      return false;
    }
    if (node.tagName === "IFRAME" && !isAllowedIframeNode(node)) {
      return false;
    }
    if (isSuspiciousOverlayNode(node)) {
      return false;
    }
    sanitizeSubtree(node);
    return true;
  }

  var origAppendChild = Node.prototype.appendChild;
  Node.prototype.appendChild = function (child) {
    if (!guardInsertedNode(child)) return child;
    return origAppendChild.call(this, child);
  };

  var origInsertBefore = Node.prototype.insertBefore;
  Node.prototype.insertBefore = function (child, ref) {
    if (!guardInsertedNode(child)) return child;
    return origInsertBefore.call(this, child, ref);
  };

  if (typeof Element !== "undefined" && Element.prototype) {
    var origAppend = Element.prototype.append;
    Element.prototype.append = function () {
      var kept = [];
      for (var i = 0; i < arguments.length; i++) {
        if (guardInsertedNode(arguments[i])) kept.push(arguments[i]);
      }
      if (kept.length === 0) return;
      return origAppend.apply(this, kept);
    };
  }

  var pendingNodes = [];
  var flushScheduled = false;

  function flushPendingNodes() {
    flushScheduled = false;
    var batch = pendingNodes;
    pendingNodes = [];
    for (var i = 0; i < batch.length; i++) {
      var n = batch[i];
      if (n && n.isConnected) {
        sanitizeSubtree(n);
      }
    }
  }

  function scheduleFlush() {
    if (flushScheduled) return;
    flushScheduled = true;
    if (typeof window.requestAnimationFrame === "function") {
      window.requestAnimationFrame(flushPendingNodes);
    } else {
      setTimeout(flushPendingNodes, 16);
    }
  }

  var observer = new MutationObserver(function (mutations) {
    for (var i = 0; i < mutations.length; i++) {
      var m = mutations[i];
      if (m.type !== "childList" || !m.addedNodes || m.addedNodes.length === 0) {
        continue;
      }
      for (var j = 0; j < m.addedNodes.length; j++) {
        var added = m.addedNodes[j];
        if (added && added.nodeType === 1 && pendingNodes.indexOf(added) === -1) {
          pendingNodes.push(added);
        }
      }
    }
    if (pendingNodes.length > 0) {
      scheduleFlush();
    }
  });

  observer.observe(document.documentElement, {
    childList: true,
    subtree: true
  });

  document.addEventListener("DOMContentLoaded", function () {
    sanitizeSubtree(document.documentElement);
  });
})();
''';

  /// Lightweight playback telemetry for measuring startup latency, buffering
  /// stalls, and dropped frames via `video.getVideoPlaybackQuality()`.
  static const String perfMonitorScript = r'''
(function () {
  if (window.__raczPerfInstalled) return;
  window.__raczPerfInstalled = true;

  var startedPlaying = false;
  var waitingCount = 0;
  var stalledCount = 0;
  var trackedVideo = null;
  var playStartWallMs = 0;
  var waitingStartWallMs = 0;
  var totalWaitingMs = 0;

  function emit(kind, video) {
    if (!window.flutter_inappwebview || !window.flutter_inappwebview.callHandler) return;
    var q = video && video.getVideoPlaybackQuality ? video.getVideoPlaybackQuality() : null;
    window.flutter_inappwebview.callHandler("onVidyPerf", {
      kind: kind,
      started: startedPlaying,
      playElapsedMs: playStartWallMs ? (Date.now() - playStartWallMs) : 0,
      waitingCount: waitingCount,
      stalledCount: stalledCount,
      totalWaitingMs: totalWaitingMs + (waitingStartWallMs ? (Date.now() - waitingStartWallMs) : 0),
      dropped: q ? (q.droppedVideoFrames || 0) : 0,
      total: q ? (q.totalVideoFrames || 0) : 0,
      corrupted: q ? (q.corruptedVideoFrames || 0) : 0,
      currentTime: video ? Number((video.currentTime || 0).toFixed(2)) : 0,
      readyState: video ? video.readyState : 0,
      paused: video ? !!video.paused : true,
      videoWidth: video ? (video.videoWidth || 0) : 0,
      videoHeight: video ? (video.videoHeight || 0) : 0,
      textTracks: video && video.textTracks ? video.textTracks.length : 0,
      audioDecoded: video ? (video.webkitAudioDecodedByteCount || 0) : 0,
      muted: video ? !!video.muted : true
    });
  }

  function attach(v) {
    if (!v || v === trackedVideo) return;
    trackedVideo = v;
    v.addEventListener("playing", function () {
      if (waitingStartWallMs) {
        totalWaitingMs += (Date.now() - waitingStartWallMs);
        waitingStartWallMs = 0;
      }
      if (!startedPlaying && v.videoWidth > 0) {
        startedPlaying = true;
        playStartWallMs = Date.now();
        emit("first_playing", v);
      }
    });
    v.addEventListener("waiting", function () {
      if (!startedPlaying) return;
      waitingCount += 1;
      if (!waitingStartWallMs) waitingStartWallMs = Date.now();
      emit("waiting", v);
    });
    v.addEventListener("stalled", function () {
      if (!startedPlaying) return;
      stalledCount += 1;
      emit("stalled", v);
    });
  }

  setInterval(function () {
    var v = document.querySelector("video");
    if (v && v !== trackedVideo) attach(v);
    if (v && !startedPlaying && !v.paused && v.readyState >= 3 && v.currentTime > 0 && v.videoWidth > 0) {
      startedPlaying = true;
      playStartWallMs = Date.now();
      emit("first_playing", v);
    }
  }, 200);

  setInterval(function () {
    var v = trackedVideo || document.querySelector("video");
    if (v && startedPlaying) emit("sample", v);
  }, 5000);
})();
''';

  /// Injected at document start on the top-level https://www.vidy.st/ document.
  static const String bridgeScript = '''
(function () {
  if (window.__raczBridgeInstalled) return;
  window.__raczBridgeInstalled = true;

  window.open = function () { return null; };

  function registerHostsFromResponse(url, text) {
    var guard = window.__raczNativeGuard;
    if (!guard || typeof guard.allowStreamHosts !== "function") return;
    var seen = {};
    var hosts = [];
    function pushHostFromUrl(rawUrl) {
      if (!rawUrl || typeof rawUrl !== "string") return;
      try {
        var parsed = new URL(rawUrl, window.location.href);
        if (parsed.protocol === "https:") {
          var h = parsed.hostname.toLowerCase();
          if (h && !seen[h]) {
            seen[h] = true;
            hosts.push(h);
          }
        }
      } catch (e) {}
    }
    pushHostFromUrl(url);
    if (text && typeof text === "string") {
      var normalized = text.replace(/\\\\\\//g, "/");
      var matches = normalized.match(/https:\\/\\/[a-z0-9.-]+/gi);
      if (matches) {
        for (var i = 0; i < matches.length; i++) {
          var h = matches[i].slice(8).toLowerCase();
          if (!seen[h]) {
            seen[h] = true;
            hosts.push(h);
          }
        }
      }
    }
    if (hosts.length > 0) {
      try { guard.allowStreamHosts(hosts.join(",")); } catch (e) {}
    }
  }

  function looksLikeSourceOrPlaylist(url, bodyText) {
    if (typeof url === "string" && url.toLowerCase().indexOf("wecollege.net") !== -1) {
      return true;
    }
    if (typeof bodyText === "string" &&
        (bodyText.indexOf("#EXTM3U") !== -1 || bodyText.indexOf("WEBVTT") !== -1)) {
      return true;
    }
    return false;
  }

  if (typeof window.fetch === "function") {
    var origFetch = window.fetch;
    window.fetch = function (input) {
      var url = typeof input === "string" ? input : (input && input.url) || "";
      var p = origFetch.apply(this, arguments);
      var urlLower = typeof url === "string" ? url.toLowerCase() : "";
      if (urlLower.indexOf("vidy.st") === -1 &&
          (urlLower.indexOf("wecollege.net") !== -1 ||
              urlLower.indexOf(".m3u8") !== -1 ||
              urlLower.indexOf(".vtt") !== -1)) {
        p.then(function (res) {
          try {
            res.clone().text().then(function (txt) {
              if (looksLikeSourceOrPlaylist(url, txt)) {
                registerHostsFromResponse(url, txt);
              }
            }).catch(function () {});
          } catch (e) {}
        }).catch(function () {});
      }
      return p;
    };
  }

  if (typeof XMLHttpRequest !== "undefined" && XMLHttpRequest.prototype) {
    var origXhrOpen = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (method, url) {
      this.__raczUrl = typeof url === "string" ? url : "";
      if (!this.__raczBound &&
          this.__raczUrl.toLowerCase().indexOf("vidy.st") === -1) {
        this.__raczBound = true;
        this.addEventListener("readystatechange", function () {
          if (this.readyState === 4 && this.status >= 200 && this.status < 400) {
            try {
              var txt = typeof this.responseText === "string" ? this.responseText : "";
              if (looksLikeSourceOrPlaylist(this.__raczUrl, txt)) {
                registerHostsFromResponse(this.__raczUrl, txt);
              }
            } catch (e) {}
          }
        });
      }
      return origXhrOpen.apply(this, arguments);
    };
  }

  window.addEventListener("message", function (event) {
    var payload = event.data;
    if (typeof payload === "string") {
      try {
        payload = JSON.parse(payload);
      } catch (e) {
        return;
      }
    }
    if (!payload || typeof payload !== "object") return;
    if (!payload.event && payload.type !== "MEDIA_DATA" && payload.type !== "PLAYER_EVENT") {
      return;
    }

    if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
      window.flutter_inappwebview.callHandler("onVidyMessage", payload);
    }
  });

  window.__raczFocusPlayer = function () {
    var frame = document.getElementById("vidy-frame") || document.querySelector("iframe");
    if (frame && frame.focus) {
      frame.focus();
    } else if (document.body && document.body.focus) {
      document.body.focus();
    }
  };
})();
''';

  static String buildHtml(Uri embedUri) {
    final escapedSrc = const HtmlEscape(HtmlEscapeMode.attribute)
        .convert(embedUri.toString());

    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100%;
      height: 100%;
      overflow: hidden;
      background-color: #0B0B0C;
    }
    iframe {
      position: fixed;
      inset: 0;
      width: 100%;
      height: 100%;
      border: 0;
      background-color: #0B0B0C;
    }
  </style>
</head>
<body>
  <iframe
    id="vidy-frame"
    src="$escapedSrc"
    width="100%"
    height="100%"
    frameborder="0"
    allowfullscreen
    allow="encrypted-media; autoplay *; fullscreen *"
  ></iframe>
  <script>$bridgeScript</script>
</body>
</html>
''';
  }
}
