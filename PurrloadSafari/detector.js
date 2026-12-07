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
      /(^|\.)vk\.com$/, /(^|\.)vkvideo\.ru$/, /(^|\.)vk\.video$/,
      /(^|\.)vkvideo\.com$/, /(^|\.)userapi\.com$/,
    ];
    return patterns.some((p) => p.test(h));
  }

  // Heuristic: does this page host a video even if we couldn't grab a URL?
  // Covers players that use blob/MSE, iframes, or only expose og:video metadata.
  function pageHasVideoSignals() {
    if (document.querySelector("video")) return true;
    if (document.querySelector(
      'iframe[src*="player"],iframe[src*="embed"],iframe[src*="video"]')) return true;
    const ogType = document.querySelector('meta[property="og:type"]')?.content || "";
    if (/video/i.test(ogType)) return true;
    if (document.querySelector(
      'meta[property="og:video"],meta[property="og:video:url"],'
      + 'meta[property="og:video:secure_url"]')) return true;
    return false;
  }

  // DRM / subscription streaming services whose video is encrypted — yt-dlp
  // cannot download them, so we hide the button entirely on these sites.
  function isUnsupportedSite() {
    const h = location.hostname;
    const blocked = [
      /(^|\.)shahid\.mbc\.net$/, /(^|\.)shahid\.net$/,
      /(^|\.)netflix\.com$/, /(^|\.)disneyplus\.com$/, /(^|\.)hotstar\.com$/,
      /(^|\.)primevideo\.com$/, /(^|\.)hulu\.com$/, /(^|\.)max\.com$/,
      /(^|\.)hbomax\.com$/, /(^|\.)tv\.apple\.com$/, /(^|\.)osnplus\.com$/,
      /(^|\.)osn\.com$/, /(^|\.)starzplay\.com$/, /(^|\.)starz\.com$/,
      /(^|\.)spotify\.com$/, /(^|\.)watchit\.com$/, /(^|\.)weyyak\.com$/,
      /(^|\.)tod\.tv$/, /(^|\.)beinsports\.com$/, /(^|\.)paramountplus\.com$/,
      /(^|\.)peacocktv\.com$/, /(^|\.)crunchyroll\.com$/,
    ];
    return blocked.some((p) => p.test(h));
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

  // A streaming fragment (HLS/DASH piece) — NOT a standalone video, so we must
  // not count these. Sites like Shahid load one video as hundreds of pieces.
  function isSegment(u) {
    return /\.(ts|m4s)(\?|#|$)/i.test(u)
        || /[?&](range|bytes|start|end|_hls_|sq)=/i.test(u)
        || /(?:seg|segment|chunk|frag|media|part|dash|hls)[-_/]?\d+/i.test(u)
        || /[-_/]\d{3,}\.(mp4|m4v|webm)(\?|#|$)/i.test(u);
  }

  // Collapse variants/segments of the SAME video to one key (strip digits in
  // the file name), so many pieces don't inflate the count.
  function sniffKey(u) {
    try {
      const x = new URL(u);
      const parts = x.pathname.split("/");
      parts[parts.length - 1] = parts[parts.length - 1].replace(/\d+/g, "#");
      return x.host + parts.join("/");
    } catch { return u; }
  }

  function addSniffed(url) {
    if (!url || !MEDIA_EXT.test(url)) return;
    if (isSegment(url)) return;                                   // ignore stream pieces
    const key = sniffKey(url);
    if (sniffed.some((s) => sniffKey(s) === key)) return;         // collapse duplicates
    if (sniffed.length >= 6) return;                              // sanity cap
    sniffed.push(url);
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

    // DRM/subscription site → no button at all.
    if (isUnsupportedSite()) return list;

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
      return list;   // known site (YouTube etc.): one entry only, no streaming duplicate
    }

    const dom = domVideos();
    list.push(...dom);
    // Sniffed stream URLs are only a FALLBACK. If the page already shows a
    // <video>, the sniffed pieces are the same video — adding them makes the
    // count balloon on streaming sites. So use sniffed only when nothing else
    // was found.
    if (dom.length === 0) list.push(...sniffedVideos());

    // Universal fallback: if nothing concrete was detected but the page clearly
    // hosts a video (a <video> tag, an embedded player, or og:video metadata),
    // offer the page URL so yt-dlp can try it — this makes ANY video site work
    // without needing a per-site rule.
    if (list.length === 0 && pageHasVideoSignals()) {
      list.push({
        type: "site",
        url: location.href,
        isDirectMediaUrl: false,
        blob: false,
        title: (document.querySelector('meta[property="og:title"]')?.content
                || document.title || "").trim(),
        poster: document.querySelector('meta[property="og:image"]')?.content || null,
        index: -1,
      });
    }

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
