// Purrload — video detection.
// Finds playable videos on the current page: <video> elements, their <source>
// children, blob/HLS sources, known site patterns (YouTube, Vimeo…), and
// sniffed media URLs reported by the background script.

const PurrloadDetector = (() => {

  // Media file extensions we treat as directly downloadable.
  const MEDIA_EXT = /\.(mp4|webm|m4v|mov|m3u8|mpd|ogv|mkv)(\?|#|$)/i;

  function pageIsYouTube() {
    return /(^|\.)youtube\.com$/.test(location.hostname)
        || location.hostname === "youtu.be";
  }

  function knownSitePattern() {
    const h = location.hostname;
    // For these sites, yt-dlp handles the page URL directly and best.
    const patterns = [
      /(^|\.)youtube\.com$/, /(^|\.)youtu\.be$/, /(^|\.)vimeo\.com$/,
      /(^|\.)dailymotion\.com$/, /(^|\.)twitch\.tv$/, /(^|\.)tiktok\.com$/,
      /(^|\.)twitter\.com$/, /(^|\.)x\.com$/, /(^|\.)facebook\.com$/,
      /(^|\.)instagram\.com$/, /(^|\.)reddit\.com$/, /(^|\.)soundcloud\.com$/,
    ];
    return patterns.some((p) => p.test(h));
  }

  // Build a stable-ish signature so we can de-dupe the same media.
  function signature(v) { return `${v.type}:${v.url}`; }

  // Extract <video> elements and their sources.
  function domVideos() {
    const results = [];
    document.querySelectorAll("video").forEach((el, i) => {
      const rect = el.getBoundingClientRect();
      const candidates = [];
      if (el.currentSrc) candidates.push(el.currentSrc);
      if (el.src) candidates.push(el.src);
      el.querySelectorAll("source").forEach((s) => { if (s.src) candidates.push(s.src); });

      // Prefer a real http(s) media URL; blob: can't be downloaded directly.
      const usable = candidates.find((u) => /^https?:/i.test(u));
      const url = usable || candidates[0] || null;
      if (!url) return;

      const isBlob = url.startsWith("blob:");
      results.push({
        type: "html5",
        url: isBlob ? location.href : url,       // blob → fall back to page URL (yt-dlp)
        isDirectMediaUrl: !isBlob && MEDIA_EXT.test(url),
        blob: isBlob,
        title: guessTitle(el) || document.title,
        poster: el.poster || null,
        width: Math.round(rect.width),
        height: Math.round(rect.height),
        index: i,
      });
    });
    return results;
  }

  function guessTitle(videoEl) {
    // Try aria-label, title, nearby heading, or og:title.
    const aria = videoEl.getAttribute("aria-label");
    if (aria) return aria.trim();
    const og = document.querySelector('meta[property="og:title"]')?.content;
    if (og) return og.trim();
    const h = document.querySelector("h1, h2");
    if (h && h.textContent.trim()) return h.textContent.trim();
    return null;
  }

  // Media URLs sniffed from network traffic by the background worker.
  let sniffed = [];
  function addSniffed(url) {
    if (!url || !MEDIA_EXT.test(url)) return;
    if (!sniffed.includes(url)) sniffed.push(url);
  }
  function sniffedVideos() {
    return sniffed.map((url, i) => ({
      type: "sniffed",
      url,
      isDirectMediaUrl: true,
      blob: false,
      title: document.title,
      poster: null,
      index: 1000 + i,
    }));
  }

  // The primary entry point. Returns a de-duplicated list of detected videos.
  function detect() {
    const list = [];

    if (knownSitePattern()) {
      list.push({
        type: pageIsYouTube() ? "youtube" : "site",
        url: location.href,
        isDirectMediaUrl: false,
        blob: false,
        title: document.title.replace(/ - YouTube$/, "").trim(),
        poster: document.querySelector('meta[property="og:image"]')?.content || null,
        index: -1,
      });
      return list;
    }

    list.push(...domVideos());
    list.push(...sniffedVideos());

    const seen = new Set();
    return list.filter((v) => {
      const sig = signature(v);
      if (seen.has(sig)) return false;
      seen.add(sig);
      return true;
    });
  }

  return { detect, addSniffed, pageIsYouTube, MEDIA_EXT };
})();
