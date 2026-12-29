/// JavaScript control helpers injected via `controller.evaluateJavascript`
/// when `https://www.vidy.st/...` is loaded as the main frame.
abstract final class VidyJsControls {
  static const String checkVideoPresenceScript = '''
(function () {
  var v = document.querySelector("video");
  var frames = Array.from(document.querySelectorAll("iframe")).map(function (f) {
    return f.src || f.id || "unnamed-iframe";
  });
  return JSON.stringify({ hasVideo: v !== null, frames: frames });
})();
''';

  static String setVideoFitScript({required bool cover}) {
    final fit = cover ? 'cover' : 'contain';
    return '''
(function () {
  var id = "racz-fullscreen-video-style";
  var st = document.getElementById(id);
  if (!st) {
    st = document.createElement("style");
    st.id = id;
    (document.head || document.documentElement).appendChild(st);
  }
  st.textContent = "html, body { margin: 0 !important; padding: 0 !important; overflow: hidden !important; background: #0B0B0C !important; } video { width: 100vw !important; height: 100vh !important; object-fit: $fit !important; }";

  var hideId = "racz-controls-hide-style";
  if (!document.getElementById(hideId)) {
    var hst = document.createElement("style");
    hst.id = hideId;
    hst.textContent = "html.racz-controls-hidden .vidy-container .header-top, html.racz-controls-hidden .vidy-container [class*='mobileCenterControls_overlayContainer'], html.racz-controls-hidden .vidy-container .pointer-events-auto.absolute.inset-0.z-30, html.racz-controls-hidden .vidy-container .vidy-controls-section { opacity: 0 !important; pointer-events: none !important; }";
    (document.head || document.documentElement).appendChild(hst);
  }
  return true;
})();
''';
  }

  static final String enforceFullscreenVideoScript =
      setVideoFitScript(cover: false);

  static const String showControlsScript = '''
(function () {
  document.documentElement.classList.remove("racz-controls-hidden");
  return true;
})();
''';

  static String seekByScript(int deltaSeconds) => '''
(function () {
  var v = document.querySelector("video");
  if (!v) return false;
  var dur = Number.isFinite(v.duration) && v.duration > 0 ? v.duration : Number.MAX_SAFE_INTEGER;
  var next = Math.max(0, Math.min(dur, (v.currentTime || 0) + ($deltaSeconds)));
  v.currentTime = next;
  return true;
})();
''';

  static const String togglePlayPauseScript = '''
(function () {
  document.documentElement.classList.remove("racz-controls-hidden");
  var btn = document.getElementById("ButtonPlay");
  if (btn) {
    btn.click();
    return true;
  }
  var v = document.querySelector("video");
  if (!v) return false;
  if (v.paused) {
    var p = v.play();
    if (p && p.catch) p.catch(function () {});
  } else {
    v.pause();
  }
  return true;
})();
''';

  static const String wakeControlsScript = '''
(function () {
  document.documentElement.classList.remove("racz-controls-hidden");
  window.__raczWakeParity = !window.__raczWakeParity;
  var jitter = window.__raczWakeParity ? 1 : -1;
  var cx = Math.round(window.innerWidth * 0.5) + jitter;
  var cy = Math.round(window.innerHeight * 0.5) + jitter;
  var video = document.querySelector("video");
  var targets = [
    document.querySelector(".pointer-events-auto.absolute.inset-0"),
    document.querySelector(".vidy-container"),
    video,
    video ? video.parentElement : null,
    document.body,
    document
  ].filter(Boolean);
  for (var i = 0; i < targets.length; i++) {
    var t = targets[i];
    try {
      t.dispatchEvent(new PointerEvent("pointermove", { bubbles: true, clientX: cx, clientY: cy, pointerType: "mouse" }));
    } catch (e) {}
    try {
      t.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: cx, clientY: cy }));
    } catch (e) {}
    try {
      t.dispatchEvent(new MouseEvent("mouseover", { bubbles: true, clientX: cx, clientY: cy }));
    } catch (e) {}
  }
  return true;
})();
''';

  /// Shared DOM overlay detection, candidate collection, inset highlight, and dispatch.
  static const String _ensureMenuHelper = r'''
window.__raczMenu = window.__raczMenu || (function () {
  var currentEl = null;
  var lastTriggerEl = null;
  var lastSubmenuTriggerEl = null;
  var pendingAutoClose = false;
  var expectSubmenuSwap = false;
  var wasOverlayOnClick = false;
  var prevOverlaySnapshot = null;
  var autoCloseTimer = null;
  var restoreFocusTimer = null;
  var prevBoxShadow = "";
  var prevOutline = "";
  var prevOutlineOffset = "";

  var BASE_SELECTOR = [
    "button",
    '[role="button"]',
    '[role="menuitem"]',
    '[role="option"]',
    '[role="switch"]',
    '[role="slider"]',
    'input[type="checkbox"]',
    'input[type="range"]',
    "button[aria-label]",
    "[aria-label][tabindex]",
    ".vidy-seek-track"
  ].join(", ");

  var EXPLICIT_TAGS = {
    BUTTON: true,
    A: true,
    INPUT: true
  };

  var EXPLICIT_ROLES = {
    button: true,
    switch: true,
    slider: true,
    menuitem: true,
    option: true
  };

  function classStr(el) {
    return el && typeof el.className === "string" ? el.className : "";
  }

  function isExplicitInteractive(el) {
    if (EXPLICIT_TAGS[el.tagName]) return true;
    var role = (el.getAttribute("role") || "").toLowerCase();
    if (EXPLICIT_ROLES[role]) return true;
    return classStr(el).indexOf("vidy-seek-track") !== -1;
  }

  function isOverlayRangeInput(el) {
    return el &&
        ((el.tagName === "INPUT" && el.type === "range") ||
            (el.getAttribute && (el.getAttribute("role") || "").toLowerCase() === "slider"));
  }

  function matchesSeekNode(el) {
    if (!el || !el.getBoundingClientRect) return false;
    var cls = classStr(el).toLowerCase();
    if (cls.indexOf("vidy-seek-track") !== -1 ||
        cls.indexOf("vidy-seek-thumb") !== -1 ||
        cls.indexOf("seek-bar") !== -1) {
      return true;
    }
    var r = el.getBoundingClientRect();
    if (isOverlayRangeInput(el)) {
      if (el.closest && el.closest(".z-50, [role='dialog'], [role='menu']")) {
        return false;
      }
      return r.width >= window.innerWidth * 0.40 && r.top >= window.innerHeight * 0.60;
    }
    return r.height > 0 &&
        r.height <= 40 &&
        r.width >= window.innerWidth * 0.40 &&
        r.top >= window.innerHeight * 0.60;
  }

  function isSeekSlider(el) {
    if (!el) return false;
    if (matchesSeekNode(el)) return true;
    if (el.parentElement && matchesSeekNode(el.parentElement)) return true;
    return false;
  }

  function isElementVisible(el, allowOffscreenScroll) {
    if (!el || !el.getBoundingClientRect) return false;
    var r = el.getBoundingClientRect();
    var minHeight = (isSeekSlider(el) || isOverlayRangeInput(el)) ? 2 : 8;
    if (r.width < 8 || r.height < minHeight) return false;
    if (!allowOffscreenScroll) {
      if (r.bottom <= 0 || r.top >= window.innerHeight || r.right <= 0 || r.left >= window.innerWidth) {
        return false;
      }
    }
    if (typeof el.checkVisibility === "function") {
      if (!el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) {
        return false;
      }
    }
    var cur = el;
    while (cur && cur.nodeType === 1) {
      var st = window.getComputedStyle(cur);
      if (st.display === "none" || st.visibility === "hidden" || parseFloat(st.opacity) === 0) {
        return false;
      }
      cur = cur.parentElement;
    }
    if (el.disabled) return false;
    return true;
  }

  function isFullscreenControl(el) {
    var aria = (el.getAttribute("aria-label") || "").toLowerCase();
    var title = (el.getAttribute("title") || "").toLowerCase();
    var testId = (el.getAttribute("data-testid") || "").toLowerCase();
    var id = (el.id || "").toLowerCase();
    var cls = classStr(el).toLowerCase();
    var hay = aria + " " + title + " " + testId + " " + id + " " + cls;
    if (hay.indexOf("fullscreen") !== -1 ||
        hay.indexOf("full screen") !== -1 ||
        hay.indexOf("maximize") !== -1 ||
        hay.indexOf("minimize") !== -1) {
      return true;
    }
    var txt = (el.innerText || "").trim();
    if (!txt && el.closest && el.closest(".vidy-controls-section") && el.getBoundingClientRect) {
      var r = el.getBoundingClientRect();
      if (r.left >= window.innerWidth * 0.75 && r.top >= window.innerHeight * 0.75) {
        return true;
      }
      var svgPath = el.querySelector("svg path");
      var d = svgPath ? (svgPath.getAttribute("d") || "").toLowerCase() : "";
      if (d.indexOf("m32 32c14.3 32 0 46.3") === 0) {
        return true;
      }
    }
    return false;
  }

  var TRANSPORT_RE = /\b(play|pause|rewind|fast[- ]?forward|forward|backward|seek\s*(back|forward)|replay)\b/i;

  function isTransportButton(el) {
    if (!el) return false;
    var aria = (el.getAttribute("aria-label") || "").toLowerCase();
    var title = (el.getAttribute("title") || "").toLowerCase();
    var label = (aria + " " + title).trim();
    if (!label) return false;
    if (/\bauto[- ]?play\b/.test(label)) return false;
    return TRANSPORT_RE.test(label);
  }

  function containsTransportOrSeek(items) {
    for (var i = 0; i < items.length; i++) {
      if (isSeekSlider(items[i]) || isTransportButton(items[i])) return true;
    }
    return false;
  }

  function isOversizedContainer(el) {
    var r = el.getBoundingClientRect();
    return r.width > window.innerWidth * 0.85 && r.height > window.innerHeight * 0.75;
  }

  function isPlayerChrome(el) {
    if (!el) return false;
    var cls = classStr(el).toLowerCase();
    if (cls.indexOf("vidy-controls") !== -1 ||
        cls.indexOf("vidy-seek") !== -1 ||
        cls.indexOf("vidy-container") !== -1 ||
        cls.indexOf("header-top") !== -1 ||
        cls.indexOf("mobilecentercontrols") !== -1) {
      return true;
    }
    if (el.querySelector &&
        (el.querySelector(".vidy-controls-section") || el.querySelector(".header-top"))) {
      return true;
    }
    return false;
  }

  function findScrollContainer(el, boundary, requireOverflow) {
    var p = el ? el.parentElement : null;
    while (p && p !== document.body && p !== document.documentElement) {
      var st = window.getComputedStyle(p);
      var isScrollableCss = st.overflowY === "auto" ||
          st.overflowY === "scroll" ||
          st.overflowY === "overlay";
      if (isScrollableCss && (!requireOverflow || p.scrollHeight > p.clientHeight + 2)) {
        return p;
      }
      if (boundary && p === boundary) break;
      p = p.parentElement;
    }
    return null;
  }

  function hasVisualContent(el) {
    if (!el) return false;
    var txt = (el.textContent || "").trim();
    if (txt.length > 0) return true;
    var aria = (el.getAttribute("aria-label") || "").trim();
    var title = (el.getAttribute("title") || "").trim();
    if (aria.length > 0 || title.length > 0) return true;
    if (el.tagName === "IMG" || el.tagName === "SVG" || el.tagName === "svg") {
      var er = el.getBoundingClientRect();
      if (er.width > 0 && er.height > 0) return true;
    }
    if (el.querySelectorAll) {
      var media = el.querySelectorAll("img, svg");
      for (var i = 0; i < media.length; i++) {
        var m = media[i];
        var mr = m.getBoundingClientRect();
        var mst = window.getComputedStyle(m);
        if (mr.width > 0 && mr.height > 0 &&
            mst.display !== "none" &&
            mst.visibility !== "hidden" &&
            parseFloat(mst.opacity) !== 0) {
          return true;
        }
      }
    }
    return false;
  }

  function isOverlayCandidateValid(el, root) {
    if (!el || !el.getBoundingClientRect) return false;
    var r = el.getBoundingClientRect();
    var isRange = isOverlayRangeInput(el);
    if (!isSeekSlider(el) && !isRange && (r.width < 20 || r.height < 20)) {
      return false;
    }
    if (isRange && (r.width < 20 || r.height < 2)) {
      return false;
    }
    if (!isSeekSlider(el) && !isRange && !isSwitchControl(el) && !hasVisualContent(el)) {
      return false;
    }
    if (root && root !== document && root.getBoundingClientRect) {
      var rootRect = root.getBoundingClientRect();
      if (r.right <= rootRect.left + 1 || r.left >= rootRect.right - 1) {
        return false;
      }
      var sc = findScrollContainer(el, root, false);
      if (sc) {
        var scRect = sc.getBoundingClientRect();
        if (r.right <= scRect.left + 1 || r.left >= scRect.right - 1) {
          return false;
        }
      } else {
        if (r.bottom <= rootRect.top + 1 || r.top >= rootRect.bottom - 1) {
          return false;
        }
        if (r.bottom <= 0 || r.top >= window.innerHeight) {
          return false;
        }
      }
    }
    return true;
  }

  function getVidyRoot() {
    return document.getElementById("__next") || document.querySelector(".vidy-container");
  }

  function isVidyOwnedControl(el) {
    if (!el || !el.isConnected) return false;
    var root = getVidyRoot();
    if (!root || !root.contains(el)) return false;
    if (el.tagName === "IFRAME" || el.tagName === "SCRIPT") return false;
    if (el.closest && (el.closest("iframe") || el.closest("[data-rht-toaster]"))) {
      return false;
    }
    var anchor = el.tagName === "A" ? el : (el.closest ? el.closest("a[href]") : null);
    if (anchor) {
      var href = (anchor.getAttribute("href") || "").trim();
      if (href && href.charAt(0) !== "#") {
        try {
          var u = new URL(href, window.location.href);
          if (u.protocol !== "https:" && u.protocol !== "http:") return false;
          var h = u.hostname.toLowerCase();
          if (h !== "vidy.st" && !h.endsWith(".vidy.st")) return false;
        } catch (e) {
          return false;
        }
      }
    }
    return true;
  }

  function collectWithin(root, allowOffscreenScroll) {
    if (!root || root === document || root === document.body || root === document.documentElement) {
      root = getVidyRoot();
    }
    if (!root) return [];
    var candidates = [];

    function isEligible(el) {
      if (!isVidyOwnedControl(el)) return false;
      if (!isElementVisible(el, allowOffscreenScroll)) return false;
      if (window.getComputedStyle(el).pointerEvents === "none") return false;
      if (isOversizedContainer(el)) return false;
      if (isFullscreenControl(el)) return false;
      if (allowOffscreenScroll && !isOverlayCandidateValid(el, root)) {
        return false;
      }
      return true;
    }

    function pushCandidate(el) {
      if (candidates.indexOf(el) !== -1) return;
      if (!isEligible(el)) return;
      candidates.push(el);
    }

    var raw = Array.from(root.querySelectorAll(BASE_SELECTOR));
    for (var i = 0; i < raw.length; i++) {
      pushCandidate(raw[i]);
    }

    var extra = Array.from(root.querySelectorAll("a[href], li, label, div, span"));
    for (var j = 0; j < extra.length; j++) {
      var cand = extra[j];
      if (candidates.indexOf(cand) !== -1) continue;
      if (!isEligible(cand)) {
        continue;
      }
      var r = cand.getBoundingClientRect();
      var minH = isSeekSlider(cand) ? 2 : (allowOffscreenScroll ? 20 : 16);
      if (r.width < (allowOffscreenScroll ? 20 : 16) || r.height < minH) continue;
      var st = window.getComputedStyle(cand);
      if (st.cursor !== "pointer") continue;
      if (!isExplicitInteractive(cand)) {
        var parent = cand.parentElement;
        if (parent && window.getComputedStyle(parent).cursor === "pointer") {
          continue;
        }
      }
      if (cand.querySelector(BASE_SELECTOR)) continue;
      pushCandidate(cand);
    }

    return candidates.filter(function (el) {
      return !candidates.some(function (other) {
        return other !== el && other.contains(el);
      });
    });
  }

  function hasHeaderControls(container) {
    if (!container) return false;
    var switches = container.querySelectorAll('[role="switch"], input[type="checkbox"]');
    for (var s = 0; s < switches.length; s++) {
      if (isElementVisible(switches[s], true)) return true;
    }
    var btns = container.querySelectorAll("button, [role='button']");
    for (var i = 0; i < btns.length; i++) {
      if (!isElementVisible(btns[i], true)) continue;
      var aria = (btns[i].getAttribute("aria-label") || "").toLowerCase();
      var txt = (btns[i].innerText || "").trim().toLowerCase();
      if (aria.indexOf("close") !== -1 ||
          aria.indexOf("back") !== -1 ||
          txt === "×" ||
          txt === "✕" ||
          txt === "←" ||
          txt === "‹" ||
          txt.indexOf("back") === 0 ||
          txt.indexOf("auto") !== -1) {
        return true;
      }
    }
    return false;
  }

  function hasEpisodeCards(items) {
    for (var i = 0; i < items.length; i++) {
      var txt = (items[i].innerText || "").trim();
      if (/\bS\d+\s*E\d+\b/i.test(txt) || /\bEpisode\s+\d+\b/i.test(txt)) {
        return true;
      }
    }
    return false;
  }

  function isEpisodesDrawer(overlay, items) {
    if (!overlay || !items || !hasEpisodeCards(items)) return false;
    var r = overlay.getBoundingClientRect();
    return r.height >= window.innerHeight * 0.70 ||
        !!overlay.querySelector('[role="switch"], input[type="checkbox"]');
  }

  function isRealPopupPanel(container, items) {
    if (!container || !items || items.length === 0) return false;
    if (containsTransportOrSeek(items)) return false;

    var cls = classStr(container);
    if (cls.indexOf("vp-fullscreen-panel") !== -1 ||
        !!container.querySelector(".vp-fullscreen-panel")) {
      return true;
    }

    var roleEls = container.querySelectorAll(
      '[role="menuitem"], [role="option"], [role="switch"], [role="radio"], [role="tab"], input[type="checkbox"]'
    );
    for (var i = 0; i < roleEls.length; i++) {
      if (isElementVisible(roleEls[i], true)) return true;
    }
    if (hasHeaderControls(container)) return true;
    if (hasEpisodeCards(items)) return true;

    // Fallback for compact vertical menus (e.g., Quality / Audio & Subtitles)
    // that render plain <button> option rows without explicit ARIA menuitem roles.
    if (isOversizedContainer(container)) return false;
    var r = container.getBoundingClientRect();
    if (r.width > window.innerWidth * 0.55 || r.height > window.innerHeight * 0.85) {
      return false;
    }
    var rowTops = [];
    for (var j = 0; j < items.length; j++) {
      var t = (items[j].innerText || "").replace(/\s+/g, " ").trim();
      if (t.length < 2 || /^\d{1,2}$/.test(t)) continue;
      var top = items[j].getBoundingClientRect().top;
      var matchedRow = false;
      for (var k = 0; k < rowTops.length; k++) {
        if (Math.abs(rowTops[k] - top) < 12) {
          matchedRow = true;
          break;
        }
      }
      if (!matchedRow) rowTops.push(top);
    }
    return rowTops.length >= 2;
  }

  function expandToEncloseHeader(panel, video) {
    var cur = panel;
    for (var hop = 0; hop < 2; hop++) {
      var p = cur.parentElement;
      if (!p || p === document.body || p === document.documentElement) break;
      if (video && p.contains(video)) break;
      if (isPlayerChrome(p) || isOversizedContainer(p)) break;
      if (!isElementVisible(p, true)) break;
      var parentItems = collectWithin(p, true);
      if (containsTransportOrSeek(parentItems)) break;
      if (!hasHeaderControls(cur) && hasHeaderControls(p)) {
        cur = p;
      } else {
        break;
      }
    }
    return cur;
  }

  function findTopmostOverlay() {
    var video = document.querySelector("video");
    var best = null;
    var bestScore = -1;

    // 1. Explicit ARIA dialogs/menus/listboxes.
    var ariaOverlays = Array.from(
      document.querySelectorAll('[role="dialog"], [aria-modal="true"], [role="menu"], [role="listbox"]')
    );
    for (var i = 0; i < ariaOverlays.length; i++) {
      var ov = ariaOverlays[i];
      if (!isElementVisible(ov, true)) continue;
      if (video && ov.contains(video)) continue;
      if (isPlayerChrome(ov)) continue;
      var items = collectWithin(ov, true);
      if (items.length === 0) continue;
      if (containsTransportOrSeek(items)) continue;
      var z = parseInt(window.getComputedStyle(ov).zIndex, 10);
      var role = (ov.getAttribute("role") || "").toLowerCase();
      var roleBonus = (role === "dialog" || ov.getAttribute("aria-modal") === "true") ? 500 : 0;
      var score = (isNaN(z) ? 10 : z) * 1000 + roleBonus + i;
      if (score >= bestScore) {
        bestScore = score;
        best = ov;
      }
    }
    if (best) return expandToEncloseHeader(best, video);

    // 2. Real popups/menus/drawers (never generic transport HUD wrappers).
    var panels = Array.from(document.querySelectorAll("div, section, aside"));
    for (var j = 0; j < panels.length; j++) {
      var p = panels[j];
      if (video && p.contains(video)) continue;
      if (isPlayerChrome(p)) continue;
      var st = window.getComputedStyle(p);
      if (st.position !== "fixed" && st.position !== "absolute") continue;
      var pz = parseInt(st.zIndex, 10);
      if (isNaN(pz) || pz < 20) continue;
      if (!isElementVisible(p, true)) continue;
      var pItems = collectWithin(p, true);
      if (!isRealPopupPanel(p, pItems)) continue;
      var pScore = pz * 10000 + j;
      if (pScore >= bestScore) {
        bestScore = pScore;
        best = p;
      }
    }
    return best ? expandToEncloseHeader(best, video) : null;
  }

  function collect() {
    var overlay = findTopmostOverlay();
    if (overlay) {
      return collectWithin(overlay, true);
    }
    return collectWithin(document, false);
  }

  function clearHighlight() {
    if (currentEl) {
      currentEl.style.boxShadow = prevBoxShadow;
      currentEl.style.outline = prevOutline;
      currentEl.style.outlineOffset = prevOutlineOffset;
      currentEl = null;
    }
  }

  function ensureScrolledIntoView(el) {
    try {
      el.scrollIntoView({ block: "nearest", inline: "nearest" });
    } catch (e) {}

    var sc = findScrollContainer(el, null, true);
    if (sc) {
      var er = el.getBoundingClientRect();
      var pr = sc.getBoundingClientRect();
      var pad = 12;
      if (er.bottom > pr.bottom - pad) {
        sc.scrollTop += (er.bottom - (pr.bottom - pad));
      } else if (er.top < pr.top + pad) {
        sc.scrollTop -= ((pr.top + pad) - er.top);
      }
    }
  }

  function highlight(el) {
    clearHighlight();
    if (!el) return false;
    currentEl = el;
    prevBoxShadow = el.style.boxShadow || "";
    prevOutline = el.style.outline || "";
    prevOutlineOffset = el.style.outlineOffset || "";

    if ((el.tagName === "INPUT" && el.type === "range") ||
        (isSeekSlider(el) && el.getBoundingClientRect().height <= 12)) {
      el.style.outline = "3px solid #E5A93B";
      el.style.outlineOffset = "1px";
    } else {
      el.style.boxShadow = prevBoxShadow
        ? "inset 0 0 0 3px #E5A93B, " + prevBoxShadow
        : "inset 0 0 0 3px #E5A93B";
    }
    ensureScrolledIntoView(el);
    return true;
  }

  function center(el) {
    var r = el.getBoundingClientRect();
    return { x: r.left + r.width * 0.5, y: r.top + r.height * 0.5 };
  }

  function debugState(action, count, list) {
    var ov = findTopmostOverlay();
    var cls = currentEl ? classStr(currentEl) : "";
    var tag = currentEl
        ? currentEl.tagName + (cls ? "." + cls.split(" ")[0] : "")
        : "none";
    var rawText = currentEl
        ? (currentEl.innerText || currentEl.textContent || currentEl.getAttribute("aria-label") || "")
        : "";
    var text = rawText.replace(/\s+/g, " ").trim().slice(0, 25);
    var rect = null;
    if (currentEl && currentEl.getBoundingClientRect) {
      var r = currentEl.getBoundingClientRect();
      rect = Math.round(r.left) + "," + Math.round(r.top) + " " + Math.round(r.width) + "x" + Math.round(r.height);
    }
    var candidates = null;
    if (ov && list && list.length &&
        (action === "enter" || action === "rescan" || action === "rescan_submenu")) {
      candidates = list.map(function (el) {
        var er = el.getBoundingClientRect();
        var et = (el.innerText || el.textContent || el.getAttribute("aria-label") || el.tagName || "")
            .replace(/\s+/g, " ")
            .trim()
            .slice(0, 25);
        return el.tagName + '("' + et + '" @' + Math.round(er.left) + "," + Math.round(er.top) + ")";
      });
    }
    return JSON.stringify({
      action: action,
      tag: tag,
      className: cls,
      text: text,
      rect: rect,
      isSeek: currentEl ? isSeekSlider(currentEl) : false,
      overlay: ov ? (ov.tagName + "." + classStr(ov).split(" ")[0]) : null,
      count: count || 0,
      candidates: candidates
    });
  }

  function pickInitial(list, overlayOpen) {
    if (!list.length) return null;
    if (overlayOpen) return list[0];

    for (var i = 0; i < list.length; i++) {
      var el = list[i];
      if (el.id === "ButtonPlay") return el;
      var aria = (el.getAttribute("aria-label") || "").toLowerCase();
      var title = (el.getAttribute("title") || "").toLowerCase();
      var label = aria + " " + title;
      if ((label.indexOf("play") !== -1 || label.indexOf("pause") !== -1) &&
          label.indexOf("auto") === -1) {
        return el;
      }
    }

    var cx = window.innerWidth * 0.5;
    var cy = window.innerHeight * 0.5;
    var best = null;
    var bestDist = Infinity;
    for (var j = 0; j < list.length; j++) {
      var c = center(list[j]);
      if (c.y < window.innerHeight * 0.20 || c.y > window.innerHeight * 0.85) {
        continue;
      }
      var d = Math.hypot(c.x - cx, c.y - cy);
      if (d < bestDist) {
        bestDist = d;
        best = list[j];
      }
    }
    return best || list[0];
  }

  function dispatchClick(el) {
    var c = center(el);
    var types = ["pointerdown", "mousedown", "pointerup", "mouseup", "click"];
    for (var i = 0; i < types.length; i++) {
      var type = types[i];
      var opts = {
        bubbles: true,
        cancelable: true,
        view: window,
        clientX: c.x,
        clientY: c.y
      };
      try {
        if (type.indexOf("pointer") === 0 && typeof PointerEvent === "function") {
          el.dispatchEvent(new PointerEvent(type, opts));
        } else {
          el.dispatchEvent(new MouseEvent(type, opts));
        }
      } catch (e) {}
    }
  }

  function clearPendingTimers() {
    if (autoCloseTimer !== null) {
      clearTimeout(autoCloseTimer);
      autoCloseTimer = null;
    }
    if (restoreFocusTimer !== null) {
      clearTimeout(restoreFocusTimer);
      restoreFocusTimer = null;
    }
    pendingAutoClose = false;
  }

  function hasTrailingChevron(el) {
    if (!el) return false;
    var txt = (el.textContent || "").replace(/\s+/g, " ").trim();
    if (/[>›→]$/.test(txt)) return true;
    var svgs = el.querySelectorAll ? el.querySelectorAll("svg") : [];
    for (var i = 0; i < svgs.length; i++) {
      var s = svgs[i];
      var cls = (s.getAttribute("class") || "").toLowerCase();
      var aria = (s.getAttribute("aria-label") || "").toLowerCase();
      var lucide = (s.getAttribute("data-lucide") || "").toLowerCase();
      var meta = cls + " " + aria + " " + lucide;
      if (meta.indexOf("check") !== -1) continue;
      if (meta.indexOf("chevron-right") !== -1 ||
          meta.indexOf("arrow-right") !== -1 ||
          meta.indexOf("caret-right") !== -1 ||
          meta.indexOf("chevron") !== -1) {
        return true;
      }
      // Also detect inline chevron SVG positioned on the trailing edge of a wide menu row.
      var elRect = el.getBoundingClientRect();
      var sr = s.getBoundingClientRect();
      if (elRect.width >= 120 && sr.left >= elRect.left + elRect.width * 0.65) {
        var pathEl = s.querySelector("path, polyline");
        var d = pathEl ? (pathEl.getAttribute("d") || pathEl.getAttribute("points") || "").toLowerCase() : "";
        if (d.indexOf("9 18 15 12 9 6") !== -1 || d.indexOf("m9 18 6-6-6-6") !== -1) {
          return true;
        }
      }
    }
    return false;
  }

  function isSubmenuTrigger(el) {
    if (!el) return false;
    if (el.hasAttribute("aria-haspopup") || el.hasAttribute("aria-expanded")) {
      return true;
    }
    if (hasTrailingChevron(el)) return true;
    var txt = (el.innerText || el.textContent || el.getAttribute("aria-label") || "")
        .replace(/\s+/g, " ")
        .trim()
        .toLowerCase();
    return /search\s*opensubtitles|customize\s*appearance|upload\s*subtitles/.test(txt);
  }

  function findBackButton(overlay) {
    if (!overlay) return null;
    var candidates = collectWithin(overlay, true);
    var ovRect = overlay.getBoundingClientRect();
    for (var i = 0; i < candidates.length; i++) {
      var el = candidates[i];
      var aria = (el.getAttribute("aria-label") || "").toLowerCase();
      var title = (el.getAttribute("title") || "").toLowerCase();
      var txt = (el.innerText || "").trim().toLowerCase();
      if (aria.indexOf("back") !== -1 ||
          title.indexOf("back") !== -1 ||
          txt === "←" ||
          txt === "‹" ||
          txt === "<" ||
          txt.indexOf("back") === 0) {
        return el;
      }
      var svgs = el.querySelectorAll ? el.querySelectorAll("svg") : [];
      for (var s = 0; s < svgs.length; s++) {
        var sMeta = ((svgs[s].getAttribute("class") || "") + " " +
            (svgs[s].getAttribute("data-lucide") || "")).toLowerCase();
        if (sMeta.indexOf("arrow-left") !== -1 || sMeta.indexOf("chevron-left") !== -1) {
          return el;
        }
      }
    }
    var topLeftBest = null;
    var topLeftScore = Infinity;
    for (var j = 0; j < candidates.length; j++) {
      var cand = candidates[j];
      var r = cand.getBoundingClientRect();
      var cTxt = (cand.innerText || "").trim();
      if (r.width <= 48 && r.height <= 48 &&
          r.top <= ovRect.top + 80 &&
          r.left <= ovRect.left + ovRect.width * 0.35 &&
          cTxt.length <= 1 &&
          !isSwitchControl(cand)) {
        var sc = (r.top - ovRect.top) + (r.left - ovRect.left);
        if (sc < topLeftScore) {
          topLeftScore = sc;
          topLeftBest = cand;
        }
      }
    }
    return topLeftBest;
  }

  function isBackButton(el, overlay) {
    if (!el) return false;
    var aria = (el.getAttribute("aria-label") || "").toLowerCase();
    var title = (el.getAttribute("title") || "").toLowerCase();
    var txt = (el.innerText || "").trim().toLowerCase();
    if (aria.indexOf("back") !== -1 ||
        title.indexOf("back") !== -1 ||
        txt === "←" ||
        txt === "‹" ||
        txt === "<" ||
        txt.indexOf("back") === 0) {
      return true;
    }
    return overlay ? el === findBackButton(overlay) : false;
  }

  function normalizeListLabels(list) {
    var out = [];
    for (var i = 0; i < list.length; i++) {
      var el = list[i];
      var raw = (el.innerText || el.textContent || el.getAttribute("aria-label") || el.tagName || "")
          .replace(/[✓✔•]/g, "")
          .replace(/\s+/g, " ")
          .trim()
          .toLowerCase();
      out.push(raw);
    }
    return out;
  }

  function buildOverlaySnapshot(overlay, list) {
    return {
      overlay: overlay,
      count: list.length,
      labels: normalizeListLabels(list),
      hasBack: !!findBackButton(overlay)
    };
  }

  function didSubmenuSwap(snap, nowOverlay, nowList) {
    if (!snap || !nowOverlay) return false;
    if (nowOverlay !== snap.overlay) return true;
    if (!snap.hasBack && findBackButton(nowOverlay)) return true;
    var nowLabels = normalizeListLabels(nowList);
    if (nowLabels.length !== snap.labels.length && Math.abs(nowLabels.length - snap.labels.length) >= 2) {
      return true;
    }
    if (snap.labels.length === 0 || nowLabels.length === 0) return false;
    var matches = 0;
    for (var i = 0; i < nowLabels.length; i++) {
      if (snap.labels.indexOf(nowLabels[i]) !== -1) matches++;
    }
    var ratio = matches / Math.max(snap.labels.length, nowLabels.length);
    return ratio < 0.6;
  }

  function pickNestedSubmenuTarget(prevList, nowList) {
    if (!nowList || nowList.length === 0) return null;
    if (prevList && prevList.length) {
      for (var i = 0; i < nowList.length; i++) {
        if (prevList.indexOf(nowList[i]) === -1) {
          return nowList[i];
        }
      }
    }
    return nowList[0];
  }

  function wakeHud() {
    window.__raczWakeParity = !window.__raczWakeParity;
    var jitter = window.__raczWakeParity ? 1 : -1;
    var cx = Math.round(window.innerWidth * 0.5) + jitter;
    var cy = Math.round(window.innerHeight * 0.5) + jitter;
    var video = document.querySelector("video");
    var targets = [
      document.querySelector(".pointer-events-auto.absolute.inset-0"),
      document.querySelector(".vidy-container"),
      video,
      video ? video.parentElement : null,
      document.body
    ].filter(Boolean);
    for (var i = 0; i < targets.length; i++) {
      var t = targets[i];
      try {
        t.dispatchEvent(new PointerEvent("pointermove", { bubbles: true, clientX: cx, clientY: cy, pointerType: "mouse" }));
      } catch (e) {}
      try {
        t.dispatchEvent(new MouseEvent("mousemove", { bubbles: true, clientX: cx, clientY: cy }));
      } catch (e) {}
    }
  }

  function isSwitchControl(el) {
    if (!el) return false;
    var role = (el.getAttribute("role") || "").toLowerCase();
    if (role === "switch") return true;
    if (el.tagName === "INPUT" && el.type === "checkbox") return true;
    if (el.querySelector && el.querySelector('[role="switch"], input[type="checkbox"]')) {
      return true;
    }
    return false;
  }

  function findCloseButton(overlay) {
    if (!overlay) return null;
    var candidates = collectWithin(overlay, true);
    var ovRect = overlay.getBoundingClientRect();
    for (var i = 0; i < candidates.length; i++) {
      var el = candidates[i];
      var aria = (el.getAttribute("aria-label") || "").toLowerCase();
      var title = (el.getAttribute("title") || "").toLowerCase();
      var txt = (el.innerText || "").trim().toLowerCase();
      if (aria.indexOf("close") !== -1 ||
          aria.indexOf("dismiss") !== -1 ||
          title.indexOf("close") !== -1 ||
          txt === "×" ||
          txt === "✕" ||
          txt === "x" ||
          txt === "close") {
        return el;
      }
    }
    var topRightBest = null;
    var topRightScore = Infinity;
    for (var j = 0; j < candidates.length; j++) {
      var cand = candidates[j];
      var r = cand.getBoundingClientRect();
      var cTxt = (cand.innerText || "").trim();
      if (r.width <= 48 && r.height <= 48 &&
          r.top <= ovRect.top + 80 &&
          r.left >= ovRect.left + ovRect.width * 0.6 &&
          cTxt.length <= 1) {
        var s = (r.top - ovRect.top) + (ovRect.right - r.right);
        if (s < topRightScore) {
          topRightScore = s;
          topRightBest = cand;
        }
      }
    }
    return topRightBest;
  }

  function isCloseButton(el, overlay) {
    if (!el) return false;
    var aria = (el.getAttribute("aria-label") || "").toLowerCase();
    var title = (el.getAttribute("title") || "").toLowerCase();
    var txt = (el.innerText || "").trim().toLowerCase();
    if (aria.indexOf("close") !== -1 ||
        aria.indexOf("dismiss") !== -1 ||
        title.indexOf("close") !== -1 ||
        txt === "×" ||
        txt === "✕" ||
        txt === "x" ||
        txt === "close") {
      return true;
    }
    return overlay ? el === findCloseButton(overlay) : false;
  }

  function dismissOverlayInternal() {
    var overlay = findTopmostOverlay();
    if (!overlay) return false;

    var backBtn = findBackButton(overlay);
    if (backBtn) {
      dispatchClick(backBtn);
      return true;
    }

    var closeBtn = findCloseButton(overlay);
    if (closeBtn) {
      dispatchClick(closeBtn);
    }

    var escOpts = { key: "Escape", code: "Escape", keyCode: 27, which: 27, bubbles: true, cancelable: true };
    try {
      overlay.dispatchEvent(new KeyboardEvent("keydown", escOpts));
      document.dispatchEvent(new KeyboardEvent("keydown", escOpts));
    } catch (e) {}

    return true;
  }

  function findStandaloneCloseButton() {
    var root = getVidyRoot();
    if (!root) return null;
    var nodes = Array.from(
      root.querySelectorAll('button, [role="button"], a, span, div')
    );
    var best = null;
    var bestRank = -1;
    var bestCornerDist = Infinity;

    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      if (!isElementVisible(el, true)) continue;
      if (isPlayerChrome(el) || isTransportButton(el) || isSeekSlider(el) || isFullscreenControl(el)) {
        continue;
      }

      var r = el.getBoundingClientRect();
      if (r.width < 16 || r.height < 16 || r.width > 160 || r.height > 80) continue;

      var role = (el.getAttribute("role") || "").toLowerCase();
      var st = window.getComputedStyle(el);
      if (st.pointerEvents === "none") continue;
      var interactive = el.tagName === "BUTTON" || role === "button" || el.tagName === "A" || st.cursor === "pointer";
      if (!interactive) continue;

      var cur = el;
      var insideChromeOrChallenge = false;
      var maxZ = 0;
      var inFloating = false;
      while (cur && cur !== document.body && cur !== document.documentElement) {
        if (isPlayerChrome(cur)) {
          insideChromeOrChallenge = true;
          break;
        }
        var cCls = classStr(cur).toLowerCase();
        var cId = (cur.id || "").toLowerCase();
        if (/cloudflare|turnstile|hcaptcha|recaptcha/.test(cCls + " " + cId)) {
          insideChromeOrChallenge = true;
          break;
        }
        var cst = window.getComputedStyle(cur);
        if (cst.position === "fixed" || cst.position === "absolute") {
          inFloating = true;
        }
        var z = parseInt(cst.zIndex, 10);
        if (!isNaN(z) && z > maxZ) maxZ = z;
        cur = cur.parentElement;
      }
      if (insideChromeOrChallenge || !inFloating) continue;

      var aria = (el.getAttribute("aria-label") || "").toLowerCase();
      var title = (el.getAttribute("title") || "").toLowerCase();
      var txt = (el.innerText || "").trim().toLowerCase();
      var explicitClose = aria.indexOf("close") !== -1 ||
          aria.indexOf("dismiss") !== -1 ||
          title.indexOf("close") !== -1 ||
          txt === "×" ||
          txt === "✕" ||
          (txt === "x" && r.width <= 56 && r.height <= 56) ||
          txt === "close";
      var topRightIcon = r.width <= 56 &&
          r.height <= 56 &&
          r.top <= window.innerHeight * 0.45 &&
          r.left >= window.innerWidth * 0.55 &&
          txt.length <= 2 &&
          (!!el.querySelector("svg") || txt.length === 1);

      if (!explicitClose && !topRightIcon) continue;

      var rank = maxZ * 1000 + (explicitClose ? 500 : 0) + i;
      var cornerDist = r.top + (window.innerWidth - r.right);
      if (rank > bestRank || (rank === bestRank && cornerDist < bestCornerDist)) {
        bestRank = rank;
        bestCornerDist = cornerDist;
        best = el;
      }
    }
    return best;
  }

  function restoreMainControlsFocus() {
    clearPendingTimers();
    expectSubmenuSwap = false;
    wasOverlayOnClick = false;
    prevOverlaySnapshot = null;
    lastSubmenuTriggerEl = null;
    window.__raczPrevMenuList = null;
    wakeHud();
    var stillOverlay = findTopmostOverlay();
    if (stillOverlay) {
      var ovList = collectWithin(stillOverlay, true);
      if (ovList.length > 0) {
        highlight(currentEl && ovList.indexOf(currentEl) !== -1 ? currentEl : ovList[0]);
      }
      return debugState("restore_overlay", ovList.length);
    }
    var mainList = collectWithin(document, false);
    if (mainList.length === 0) {
      clearHighlight();
      return debugState("restore_main", 0);
    }
    if (lastTriggerEl &&
        lastTriggerEl.isConnected &&
        mainList.indexOf(lastTriggerEl) !== -1) {
      highlight(lastTriggerEl);
    } else {
      highlight(pickInitial(mainList, false));
    }
    return debugState("restore_main", mainList.length);
  }

  return {
    enter: function () {
      document.documentElement.classList.remove("racz-controls-hidden");
      clearPendingTimers();
      wasOverlayOnClick = false;
      var overlay = findTopmostOverlay();
      var list = overlay ? collectWithin(overlay, true) : collectWithin(document, false);
      if (list.length === 0) {
        clearHighlight();
        return debugState("enter", 0);
      }
      if (currentEl && list.indexOf(currentEl) !== -1) {
        highlight(currentEl);
      } else {
        highlight(pickInitial(list, !!overlay));
      }
      return debugState("enter", list.length, list);
    },
    rescan: function (prevSet) {
      document.documentElement.classList.remove("racz-controls-hidden");
      if (pendingAutoClose || restoreFocusTimer !== null) {
        return debugState("rescan_closing", 0);
      }
      var overlay = findTopmostOverlay();
      if (!overlay && wasOverlayOnClick) {
        return restoreMainControlsFocus();
      }
      var list = overlay ? collectWithin(overlay, true) : collectWithin(document, false);
      if (list.length === 0) {
        clearHighlight();
        return debugState("rescan", 0);
      }
      if (overlay && expectSubmenuSwap) {
        var swapped = didSubmenuSwap(prevOverlaySnapshot, overlay, list);
        if (swapped) {
          expectSubmenuSwap = false;
          prevOverlaySnapshot = null;
          highlight(pickNestedSubmenuTarget(prevSet, list));
          return debugState("rescan_submenu", list.length, list);
        }
        if (lastSubmenuTriggerEl &&
            lastSubmenuTriggerEl.isConnected &&
            list.indexOf(lastSubmenuTriggerEl) !== -1) {
          highlight(lastSubmenuTriggerEl);
          return debugState("rescan_parent", list.length, list);
        }
        expectSubmenuSwap = false;
        prevOverlaySnapshot = null;
      }
      if (prevSet && prevSet.length) {
        for (var i = 0; i < list.length; i++) {
          if (prevSet.indexOf(list[i]) === -1) {
            highlight(list[i]);
            return debugState("rescan", list.length, list);
          }
        }
      }
      if (currentEl && list.indexOf(currentEl) !== -1) {
        highlight(currentEl);
      } else {
        highlight(pickInitial(list, !!overlay));
      }
      return debugState("rescan", list.length, list);
    },
    move: function (dir) {
      clearPendingTimers();
      wasOverlayOnClick = false;
      var overlay = findTopmostOverlay();
      var list = overlay ? collectWithin(overlay, true) : collectWithin(document, false);
      if (list.length === 0) return debugState("move_" + dir, 0);
      if (!currentEl || list.indexOf(currentEl) === -1) {
        highlight(pickInitial(list, !!overlay));
        return debugState("move_" + dir, list.length);
      }

      var fromRect = currentEl.getBoundingClientRect();
      var from = center(currentEl);

      if (isSeekSlider(currentEl)) {
        if (dir === "left" || dir === "right") {
          highlight(currentEl);
          return debugState("seek_" + dir, list.length);
        }
        if (dir === "up" || dir === "down") {
          var sliderTarget = null;
          var sliderScore = Infinity;
          for (var si = 0; si < list.length; si++) {
            var sc = list[si];
            if (sc === currentEl) continue;
            var scCenter = center(sc);
            var primaryDist = 0;
            if (dir === "up") {
              if (scCenter.y >= fromRect.top) continue;
              primaryDist = fromRect.top - scCenter.y;
            } else {
              if (scCenter.y <= fromRect.bottom) continue;
              primaryDist = scCenter.y - fromRect.bottom;
            }
            var score = primaryDist + Math.abs(scCenter.x - from.x) * 0.35;
            if (score < sliderScore) {
              sliderScore = score;
              sliderTarget = sc;
            }
          }
          if (sliderTarget) {
            highlight(sliderTarget);
          }
          return debugState("move_" + dir, list.length);
        }
      }

      if (isOverlayRangeInput(currentEl) && (dir === "left" || dir === "right")) {
        if (currentEl.tagName === "INPUT" && currentEl.type === "range") {
          try {
            if (dir === "left") currentEl.stepDown();
            else currentEl.stepUp();
            currentEl.dispatchEvent(new Event("input", { bubbles: true }));
            currentEl.dispatchEvent(new Event("change", { bubbles: true }));
          } catch (e) {}
          return debugState("range_" + dir, list.length);
        }
      }

      var isVertical = (dir === "up" || dir === "down");
      var clampScrollList = (overlay && dir === "down" && isEpisodesDrawer(overlay, list))
          ? findScrollContainer(currentEl, overlay, false)
          : null;

      function findBest(strictColumn, crossWeight) {
        var best = null;
        var bestScore = Infinity;
        for (var i = 0; i < list.length; i++) {
          var cand = list[i];
          if (cand === currentEl) continue;
          if (clampScrollList && !clampScrollList.contains(cand)) continue;
          var toRect = cand.getBoundingClientRect();
          var to = center(cand);
          var dx = to.x - from.x;
          var dy = to.y - from.y;
          var primary = 0;
          var cross = 0;

          if (dir === "right") {
            if (dx <= 4) continue;
            primary = dx;
            cross = Math.abs(dy);
          } else if (dir === "left") {
            if (dx >= -4) continue;
            primary = -dx;
            cross = Math.abs(dy);
          } else if (dir === "down") {
            if (dy <= 4) continue;
            if (strictColumn && Math.abs(dx) > Math.max(fromRect.width, toRect.width)) {
              continue;
            }
            primary = dy;
            cross = Math.abs(dx);
          } else if (dir === "up") {
            if (dy >= -4) continue;
            if (strictColumn && Math.abs(dx) > Math.max(fromRect.width, toRect.width)) {
              continue;
            }
            primary = -dy;
            cross = Math.abs(dx);
          }

          var score = primary + cross * crossWeight;
          if (score < bestScore) {
            bestScore = score;
            best = cand;
          }
        }
        return best;
      }

      var target = isVertical
          ? (findBest(true, 1.4) || findBest(false, 0.35))
          : findBest(false, 2.2);

      if (target) {
        highlight(target);
      }
      return debugState("move_" + dir, list.length);
    },
    click: function () {
      document.documentElement.classList.remove("racz-controls-hidden");
      if (!currentEl || !isVidyOwnedControl(currentEl)) {
        clearHighlight();
        return debugState("click_blocked", 0);
      }
      clearPendingTimers();
      if (isSeekSlider(currentEl)) {
        wasOverlayOnClick = false;
        window.__raczPrevMenuList = null;
        var bp = document.getElementById("ButtonPlay");
        if (bp) {
          bp.click();
          return debugState("click_seek_toggle", 1);
        }
        var v = document.querySelector("video");
        if (v) {
          if (v.paused) {
            var p = v.play();
            if (p && p.catch) p.catch(function () {});
          } else {
            v.pause();
          }
        }
        return debugState("click_seek_toggle", 1);
      }

      var openOverlay = findTopmostOverlay();
      if (openOverlay === null) {
        lastTriggerEl = currentEl;
        lastSubmenuTriggerEl = null;
        expectSubmenuSwap = false;
        wasOverlayOnClick = false;
        prevOverlaySnapshot = null;
        window.__raczPrevMenuList = collect();
        dispatchClick(currentEl);
        return debugState("click", window.__raczPrevMenuList.length);
      }

      var prevList = collectWithin(openOverlay, true);
      var keepOpenSwitch = isSwitchControl(currentEl);
      var explicitClose = isCloseButton(currentEl, openOverlay);
      var explicitBack = isBackButton(currentEl, openOverlay);
      var submenuTrigger = isSubmenuTrigger(currentEl);
      var clickedTxt = (currentEl.innerText || "").replace(/\s+/g, " ").trim();
      var stayInPanelControl = keepOpenSwitch ||
          currentEl.tagName === "INPUT" ||
          /^[+-]\d+(\.\d+)?s?$|^reset$/i.test(clickedTxt);

      prevOverlaySnapshot = buildOverlaySnapshot(openOverlay, prevList);
      window.__raczPrevMenuList = prevList;

      if (submenuTrigger) {
        lastSubmenuTriggerEl = currentEl;
        expectSubmenuSwap = true;
        wasOverlayOnClick = false;
        dispatchClick(currentEl);
        return debugState("click_submenu", prevList.length);
      }

      if (explicitBack) {
        expectSubmenuSwap = true;
        wasOverlayOnClick = true;
        dispatchClick(currentEl);
        return debugState("click_back", prevList.length);
      }

      expectSubmenuSwap = false;
      wasOverlayOnClick = !stayInPanelControl;
      dispatchClick(currentEl);

      if (!stayInPanelControl && !explicitClose) {
        pendingAutoClose = true;
        autoCloseTimer = setTimeout(function () {
          autoCloseTimer = null;
          if (!pendingAutoClose) return;
          var nowOverlay = findTopmostOverlay();
          if (nowOverlay !== null) {
            var nowList = collectWithin(nowOverlay, true);
            if (didSubmenuSwap(prevOverlaySnapshot, nowOverlay, nowList)) {
              pendingAutoClose = false;
              wasOverlayOnClick = false;
              prevOverlaySnapshot = null;
              window.__raczPrevMenuList = null;
              highlight(pickNestedSubmenuTarget(prevList, nowList));
              return;
            }
            dismissOverlayInternal();
            restoreFocusTimer = setTimeout(function () {
              restoreFocusTimer = null;
              restoreMainControlsFocus();
            }, 100);
          } else {
            restoreMainControlsFocus();
          }
        }, 180);
      }

      return debugState("click", prevList.length);
    },
    dismissOverlay: function () {
      clearPendingTimers();
      var ov = findTopmostOverlay();
      if (ov) {
        var prevList = collectWithin(ov, true);
        prevOverlaySnapshot = buildOverlaySnapshot(ov, prevList);
        window.__raczPrevMenuList = prevList;
        expectSubmenuSwap = !!findBackButton(ov);
      }
      var dismissed = dismissOverlayInternal();
      if (dismissed) {
        wasOverlayOnClick = true;
      }
      return dismissed;
    },
    clickPopupClose: function () {
      clearPendingTimers();
      var ov = findTopmostOverlay();
      if (ov) {
        var ovClose = findCloseButton(ov);
        if (ovClose) {
          dispatchClick(ovClose);
          return true;
        }
      }
      var standalone = findStandaloneCloseButton();
      if (standalone) {
        dispatchClick(standalone);
        return true;
      }
      return false;
    },
    exit: function () {
      clearPendingTimers();
      expectSubmenuSwap = false;
      wasOverlayOnClick = false;
      prevOverlaySnapshot = null;
      lastTriggerEl = null;
      lastSubmenuTriggerEl = null;
      window.__raczPrevMenuList = null;
      clearHighlight();
      return true;
    },
    autoHideIfIdle: function () {
      var hideId = "racz-controls-hide-style";
      if (!document.getElementById(hideId)) {
        var hst = document.createElement("style");
        hst.id = hideId;
        hst.textContent = "html.racz-controls-hidden .vidy-container .header-top, html.racz-controls-hidden .vidy-container [class*='mobileCenterControls_overlayContainer'], html.racz-controls-hidden .vidy-container .pointer-events-auto.absolute.inset-0.z-30, html.racz-controls-hidden .vidy-container .vidy-controls-section { opacity: 0 !important; pointer-events: none !important; }";
        (document.head || document.documentElement).appendChild(hst);
      }
      if (findTopmostOverlay() !== null) {
        document.documentElement.classList.remove("racz-controls-hidden");
        return JSON.stringify({ hidden: false, reason: "overlay" });
      }
      var v = document.querySelector("video");
      if (v && v.paused) {
        document.documentElement.classList.remove("racz-controls-hidden");
        return JSON.stringify({ hidden: false, reason: "paused" });
      }
      this.exit();
      if (document.activeElement &&
          typeof document.activeElement.blur === "function") {
        document.activeElement.blur();
      }
      document.documentElement.classList.add("racz-controls-hidden");
      return JSON.stringify({ hidden: true });
    }
  };
})();
''';

  static const String enterMenuScript = '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.enter();
})();
''';

  static String moveMenuScript(String direction) => '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.move("$direction");
})();
''';

  static const String clickMenuScript = '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.click();
})();
''';

  static const String rescanMenuScript = '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.rescan(window.__raczPrevMenuList || null);
})();
''';

  static const String dismissOverlayScript = '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.dismissOverlay();
})();
''';

  static const String clickPopupCloseScript = '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.clickPopupClose();
})();
''';

  static const String exitMenuScript = '''
(function () {
  if (window.__raczMenu) {
    return window.__raczMenu.exit();
  }
  return true;
})();
''';

  static const String autoHideIfIdleScript = '''
(function () {
  $_ensureMenuHelper
  return window.__raczMenu.autoHideIfIdle();
})();
''';
}
