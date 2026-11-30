/**
 * DAB Media Sniffer - fullscreen orientation helper.
 *
 * Runs in every frame so embedded players (YouTube iframe, news-site video
 * widgets) also report the fullscreen media's intrinsic aspect ratio. The app
 * uses it to lock landscape for wide video and portrait for tall video.
 */
(function () {
  "use strict";

  var APP = "dab.sniffer";

  function send(payload) {
    try {
      var r = browser.runtime.sendNativeMessage(APP, payload);
      if (r && typeof r.then === "function") r.then(function () {}, function () {});
    } catch (e) {}
  }

  function pickFullscreenMedia(el) {
    if (!el) return null;
    var tag = (el.tagName || "").toUpperCase();
    // The top frame sees an iframe as its fullscreenElement when a player
    // inside the iframe goes fullscreen; the iframe's own script reports the
    // real video dimensions.
    if (tag === "IFRAME" || tag === "FRAME") return null;

    var videos = [];
    var images = [];
    try {
      if (tag === "VIDEO") videos.push(el);
      else if (tag === "IMG") images.push(el);
      if (el.querySelectorAll) {
        var vlist = el.querySelectorAll("video");
        for (var i = 0; i < vlist.length; i++) videos.push(vlist[i]);
        var ilist = el.querySelectorAll("img");
        for (var j = 0; j < ilist.length; j++) images.push(ilist[j]);
      }
      if (!videos.length) {
        var allVideos = document.querySelectorAll("video");
        for (var k = 0; k < allVideos.length; k++) videos.push(allVideos[k]);
      }
    } catch (e) {}

    var bestVideo = null;
    var bestScore = -1;
    for (var v = 0; v < videos.length; v++) {
      var vid = videos[v];
      if (!vid.videoWidth || !vid.videoHeight) continue;
      var score = vid.videoWidth * vid.videoHeight;
      try {
        var r = vid.getBoundingClientRect();
        var visible = Math.max(0, r.width) * Math.max(0, r.height);
        if (visible > 0) score = visible * (vid.paused ? 0.5 : 1);
      } catch (e2) {}
      if (score > bestScore) { bestScore = score; bestVideo = vid; }
    }
    if (bestVideo) return { width: bestVideo.videoWidth, height: bestVideo.videoHeight };

    var bestImage = null;
    var bestImageScore = -1;
    for (var im = 0; im < images.length; im++) {
      var img = images[im];
      if (!img.naturalWidth || !img.naturalHeight) continue;
      var iscore = img.naturalWidth * img.naturalHeight;
      if (iscore > bestImageScore) { bestImageScore = iscore; bestImage = img; }
    }
    if (bestImage) return { width: bestImage.naturalWidth, height: bestImage.naturalHeight };
    return null;
  }

  var fullscreenTimers = [];

  function reportFullscreen() {
    var el = document.fullscreenElement;
    if (!el) return;
    var tag = (el.tagName || "").toUpperCase();
    if (tag === "IFRAME" || tag === "FRAME") return;
    var dims = pickFullscreenMedia(el);
    var width = dims ? dims.width : 0;
    var height = dims ? dims.height : 0;
    try { console.log("[DAB-FS] selected=" + width + "x" + height); } catch (e) {}
    send({
      type: "fullscreen",
      fullscreen: true,
      width: width | 0,
      height: height | 0,
      pageUrl: location.href
    });
  }

  function onFullscreenChange() {
    var el = document.fullscreenElement;
    for (var t = 0; t < fullscreenTimers.length; t++) clearTimeout(fullscreenTimers[t]);
    fullscreenTimers = [];
    if (!el) {
      send({ type: "fullscreen", fullscreen: false, width: 0, height: 0, pageUrl: location.href });
      return;
    }
    var tag = (el.tagName || "").toUpperCase();
    if (tag === "IFRAME" || tag === "FRAME") return;
    reportFullscreen();
    // The main video can be recreated or start at 0x0 when entering fullscreen;
    // re-read after metadata and layout settle so the final ratio is accurate.
    var delays = [200, 600, 1200, 2500, 4000];
    for (var d = 0; d < delays.length; d++) {
      fullscreenTimers.push(setTimeout(function () {
        if (document.fullscreenElement) reportFullscreen();
      }, delays[d]));
    }
  }

  document.addEventListener("fullscreenchange", onFullscreenChange, true);
  document.addEventListener("webkitfullscreenchange", onFullscreenChange, true);
})();
