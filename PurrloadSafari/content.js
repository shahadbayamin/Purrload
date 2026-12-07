// Purrload — content script.
// Detects videos, shows the floating button/menu, and forwards download
// requests to the background worker (which does all localhost networking).

(function () {
  // Don't inject into extension pages, frames we don't care about, etc.
  if (window.top !== window && window.innerWidth < 200) return;

  const port = purrBrowser.runtime.connect({ name: "purrload-content" });

  // --- Wire the UI ---------------------------------------------------------

  PurrloadUI.setDownloadHandler((video, quality) => {
    const request = {
      url: video.url,
      pageUrl: location.href,
      quality,
      audioFormat: quality === "audio" ? "m4a" : undefined,
      title: video.title || document.title,
      subtitles: false,
      thumbnail: video.poster || undefined,
      thumbnailFile: false,
      isDirectMediaUrl: !!video.isDirectMediaUrl,
      headers: { Referer: location.href, "User-Agent": navigator.userAgent },
    };
    // Send over the long-lived PORT (more reliable in Safari than
    // runtime.sendMessage). Live progress arrives back via SSE broadcast.
    port.postMessage({ type: "download", request });
  });

  // --- Messages from background -------------------------------------------

  port.onMessage.addListener((msg) => {
    if (msg.type === "status") {
      PurrloadUI.setAppOnline(msg.online);
    } else if (msg.type === "event") {
      const d = msg.payload;
      if (!d || !d.id) return;
      PurrloadUI.toast(d.id, { title: d.title, state: d.state, progress: d.progress });
    } else if (msg.type === "downloadError") {
      // Surface any download failure visibly on the page.
      PurrloadUI.toast("err-" + Date.now(),
        { title: "⚠️ " + msg.message, state: "failed", progress: 0 });
    }
  });

  // Media URLs sniffed by the background worker for THIS tab.
  purrBrowser.runtime.onMessage.addListener((msg) => {
    if (msg && msg.type === "sniffed") {
      PurrloadDetector.addSniffed(msg.url);
      scheduleDetect();
    }
  });

  // Ask the background whether the app is online right now.
  purrBrowser.runtime.sendMessage({ type: "ping" })
    .then((r) => PurrloadUI.setAppOnline(!!(r && r.online)))
    .catch(() => PurrloadUI.setAppOnline(false));

  // --- Detection loop ------------------------------------------------------

  let detectTimer = null;
  function scheduleDetect() {
    clearTimeout(detectTimer);
    detectTimer = setTimeout(runDetect, 400);
  }
  function runDetect() {
    try { PurrloadUI.update(PurrloadDetector.detect()); } catch { /* ignore */ }
  }

  // React to SPA navigation + dynamically added players.
  const observer = new MutationObserver(scheduleDetect);
  observer.observe(document.documentElement, { childList: true, subtree: true });

  let lastUrl = location.href;
  setInterval(() => {
    if (location.href !== lastUrl) { lastUrl = location.href; scheduleDetect(); }
  }, 1000);

  window.addEventListener("loadeddata", scheduleDetect, true);
  document.addEventListener("DOMContentLoaded", scheduleDetect);
  runDetect();
})();
