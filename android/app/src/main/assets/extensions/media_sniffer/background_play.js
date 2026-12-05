/**
 * Keeps media playback (YouTube, HTML5 video/audio) running in background /
 * lockscreen mode when the user has enabled Background & lockscreen play in
 * Settings. Controlled live from native BrowserBehaviorStore via ExtensionManager.
 */
(function () {
  "use strict";

  var APP = "dab.sniffer";
  var bgPlayEnabled = false;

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

  window.addEventListener("visibilitychange", blockWhenEnabled, true);
  window.addEventListener("webkitvisibilitychange", blockWhenEnabled, true);
  document.addEventListener("visibilitychange", blockWhenEnabled, true);
  document.addEventListener("webkitvisibilitychange", blockWhenEnabled, true);

  function applyConfig(cfg) {
    if (typeof cfg === "boolean") {
      bgPlayEnabled = cfg;
    } else if (cfg && typeof cfg.enabled === "boolean") {
      bgPlayEnabled = cfg.enabled;
    }
  }

  try {
    var initReq = browser.runtime.sendNativeMessage(APP, { type: "getBackgroundPlayConfig" });
    if (initReq && typeof initReq.then === "function") {
      initReq.then(applyConfig, function () {});
    }
  } catch (e) {}

  try {
    var port = browser.runtime.connectNative(APP);
    if (port && port.onMessage) {
      port.onMessage.addListener(applyConfig);
    }
  } catch (e) {}
})();
