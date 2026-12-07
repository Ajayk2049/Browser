/**
 * Keeps media playback (YouTube, HTML5 video/audio) running in background /
 * lockscreen mode when the user has enabled Background & lockscreen play in
 * Settings. Controlled live from native BrowserBehaviorStore via ExtensionManager.
 */
(function () {
  "use strict";

  var APP = "dab.sniffer";
  var bgPlayEnabled = false;
  var inPipMode = false;

  try {
    var pageDocProto = Document.prototype.wrappedJSObject || Document.prototype;
    var origHidden = Object.getOwnPropertyDescriptor(pageDocProto, "hidden");
    var origVis = Object.getOwnPropertyDescriptor(pageDocProto, "visibilityState");
    var origWebkitHidden = Object.getOwnPropertyDescriptor(pageDocProto, "webkitHidden");
    var origWebkitVis = Object.getOwnPropertyDescriptor(pageDocProto, "webkitVisibilityState");

    if (origHidden && origHidden.configurable) {
      Object.defineProperty(pageDocProto, "hidden", {
        configurable: true,
        enumerable: true,
        get: exportFunction(function () {
          if (bgPlayEnabled) return false;
          return origHidden.get ? origHidden.get.call(this) : false;
        }, window.wrappedJSObject || window)
      });
    }

    if (origVis && origVis.configurable) {
      Object.defineProperty(pageDocProto, "visibilityState", {
        configurable: true,
        enumerable: true,
        get: exportFunction(function () {
          if (bgPlayEnabled) return "visible";
          return origVis.get ? origVis.get.call(this) : "visible";
        }, window.wrappedJSObject || window)
      });
    }

    if (origWebkitHidden && origWebkitHidden.configurable) {
      Object.defineProperty(pageDocProto, "webkitHidden", {
        configurable: true,
        enumerable: true,
        get: exportFunction(function () {
          if (bgPlayEnabled) return false;
          return origWebkitHidden.get ? origWebkitHidden.get.call(this) : false;
        }, window.wrappedJSObject || window)
      });
    }

    if (origWebkitVis && origWebkitVis.configurable) {
      Object.defineProperty(pageDocProto, "webkitVisibilityState", {
        configurable: true,
        enumerable: true,
        get: exportFunction(function () {
          if (bgPlayEnabled) return "visible";
          return origWebkitVis.get ? origWebkitVis.get.call(this) : "visible";
        }, window.wrappedJSObject || window)
      });
    }
  } catch (e) {}

  function blockWhenEnabled(e) {
    if (bgPlayEnabled && e && typeof e.stopImmediatePropagation === "function") {
      e.stopImmediatePropagation();
    }
  }

  function blockOrientationInPip(e) {
    if (inPipMode && e && typeof e.stopImmediatePropagation === "function") {
      e.stopImmediatePropagation();
    }
  }

  window.addEventListener("visibilitychange", blockWhenEnabled, true);
  window.addEventListener("webkitvisibilitychange", blockWhenEnabled, true);
  document.addEventListener("visibilitychange", blockWhenEnabled, true);
  document.addEventListener("webkitvisibilitychange", blockWhenEnabled, true);
  window.addEventListener("orientationchange", blockOrientationInPip, true);
  window.addEventListener("resize", blockOrientationInPip, true);

  try {
    var winProto = window.wrappedJSObject || window;
    if (pageDocProto) {
      var origExitFs = pageDocProto.exitFullscreen;
      if (typeof origExitFs === "function") {
        pageDocProto.exitFullscreen = exportFunction(function () {
          if (inPipMode) return winProto.Promise.resolve();
          return origExitFs.apply(this, arguments);
        }, winProto);
      }
      var origWebkitExitFs = pageDocProto.webkitExitFullscreen;
      if (typeof origWebkitExitFs === "function") {
        pageDocProto.webkitExitFullscreen = exportFunction(function () {
          if (inPipMode) return;
          return origWebkitExitFs.apply(this, arguments);
        }, winProto);
      }
    }
    if (winProto.screen && winProto.screen.orientation && typeof winProto.screen.orientation.addEventListener === "function") {
      winProto.screen.orientation.addEventListener("change", blockOrientationInPip, true);
    }
  } catch (e) {}

  function applyConfig(cfg) {
    if (typeof cfg === "boolean") {
      bgPlayEnabled = cfg;
    } else if (cfg && typeof cfg.enabled === "boolean") {
      bgPlayEnabled = cfg.enabled;
      if (typeof cfg.inPip === "boolean") {
        inPipMode = cfg.inPip;
      }
    }
  }

  var portConnected = false;

  function ensureNativePort() {
    if (portConnected) return;
    try {
      var port = browser.runtime.connectNative(APP);
      if (port && port.onMessage) {
        portConnected = true;
        port.onMessage.addListener(applyConfig);
        if (port.onDisconnect) {
          port.onDisconnect.addListener(function () { portConnected = false; });
        }
      }
    } catch (e) {
      portConnected = false;
    }
  }

  function refreshConfig() {
    ensureNativePort();
    try {
      var req = browser.runtime.sendNativeMessage(APP, { type: "getBackgroundPlayConfig" });
      if (req && typeof req.then === "function") {
        req.then(applyConfig, function () {});
      }
    } catch (e) {}
  }

  refreshConfig();
  document.addEventListener("play", refreshConfig, true);
  document.addEventListener("visibilitychange", refreshConfig, true);
  window.addEventListener("pageshow", refreshConfig, true);
  window.addEventListener("focus", refreshConfig, true);
})();
