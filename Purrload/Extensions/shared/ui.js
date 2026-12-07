// Purrload — injected UI (floating button + quality menu + toasts).
// Everything lives inside a Shadow DOM so page styles never leak in.

const PurrloadUI = (() => {
  let host, root, button, panel, toastWrap;
  let onDownload = null;      // (video, quality) => {}
  let currentVideos = [];
  let appOnline = false;

  // The Purrload cat image, served from the extension's bundled icons.
  const ICON_URL = (() => {
    try { return purrBrowser.runtime.getURL("icons/icon-128.png"); }
    catch { return ""; }
  })();
  const catImg = (size) =>
    `<img src="${ICON_URL}" width="${size}" height="${size}" alt="Purrload" style="display:block;object-fit:contain;">`;

  const msg = (key, subs) => {
    try { return purrBrowser.i18n.getMessage(key, subs) || key; } catch { return key; }
  };

  function ensureMounted() {
    if (host) return;
    host = document.createElement("div");
    host.id = "purrload-host";
    host.style.all = "initial";
    root = host.attachShadow({ mode: "open" });

    const style = document.createElement("style");
    style.textContent = CSS;
    root.appendChild(style);

    button = document.createElement("button");
    button.className = "purr-fab";
    button.type = "button";
    button.innerHTML = `${catImg(48)}<span class="purr-badge" hidden>0</span>`;
    button.title = "Purrload";
    button.addEventListener("click", togglePanel);
    root.appendChild(button);

    panel = document.createElement("div");
    panel.className = "purr-panel";
    panel.hidden = true;
    root.appendChild(panel);

    toastWrap = document.createElement("div");
    toastWrap.className = "purr-toasts";
    root.appendChild(toastWrap);

    document.documentElement.appendChild(host);

    document.addEventListener("click", (e) => {
      if (!host.contains(e.target)) hidePanel();
    });
  }

  function setDownloadHandler(fn) { onDownload = fn; }

  function setAppOnline(online) {
    appOnline = online;
    if (button) button.classList.toggle("offline", !online);
  }

  function update(videos) {
    ensureMounted();
    currentVideos = videos || [];
    const badge = button.querySelector(".purr-badge");
    if (currentVideos.length > 0) {
      badge.hidden = false;
      badge.textContent = String(currentVideos.length);
      host.style.display = "";
    } else {
      badge.hidden = true;
      host.style.display = "none";
      hidePanel();
    }
  }

  function togglePanel() {
    if (panel.hidden) showPanel(); else hidePanel();
  }
  function hidePanel() { if (panel) panel.hidden = true; }

  function showPanel() {
    renderPanel();
    panel.hidden = false;
  }

  function renderPanel() {
    if (!appOnline) {
      panel.innerHTML = `
        <div class="purr-head">${catImg(18)}<b>Purrload</b></div>
        <div class="purr-offline">
          <p>${msg("app_offline")}</p>
          <span>${msg("app_offline_hint")}</span>
        </div>`;
      return;
    }

    const items = currentVideos.map((v, i) => {
      const label = v.type === "youtube" ? "downloads"
                  : v.type === "site" ? (new URL(v.url).hostname)
                  : (v.blob ? msg("stream_video") : msg("video_n", String(i + 1)));
      const title = (v.title || label).slice(0, 80);
      return `
        <div class="purr-video" data-idx="${i}">
          <div class="purr-video-title">${escapeHtml(title)}</div>
          <div class="purr-video-sub">${escapeHtml(label)}</div>
          <div class="purr-qualities">
            ${PURRLOAD_QUALITIES.map((q) =>
              `<button class="purr-q" data-idx="${i}" data-q="${q.value}">${msg(q.labelKey)}</button>`
            ).join("")}
          </div>
        </div>`;
    }).join("");

    panel.innerHTML = `
      <div class="purr-head">${catImg(18)}<b>Purrload</b>
        <span class="purr-count">${currentVideos.length}</span></div>
      <div class="purr-list">${items || `<div class="purr-empty">${msg("no_video")}</div>`}</div>`;

    panel.querySelectorAll(".purr-q").forEach((btn) => {
      btn.addEventListener("click", () => {
        const v = currentVideos[Number(btn.dataset.idx)];
        if (v && onDownload) onDownload(v, btn.dataset.q);
        flash(btn);
      });
    });
  }

  function flash(btn) {
    btn.classList.add("purr-q-hit");
    setTimeout(() => btn.classList.remove("purr-q-hit"), 600);
  }

  // Toasts show live progress from SSE.
  const toasts = new Map();  // id -> element
  function toast(id, { title, state, progress }) {
    return; // on-page download popups disabled — progress is tracked in the app menu
    ensureMounted();
    let el = toasts.get(id);
    if (!el) {
      el = document.createElement("div");
      el.className = "purr-toast";
      el.innerHTML = `<div class="purr-toast-title"></div>
        <div class="purr-bar"><div class="purr-bar-fill"></div></div>
        <div class="purr-toast-state"></div>`;
      toastWrap.appendChild(el);
      toasts.set(id, el);
    }
    el.querySelector(".purr-toast-title").textContent = title || "";
    el.querySelector(".purr-bar-fill").style.width = `${Math.round((progress || 0) * 100)}%`;
    el.querySelector(".purr-toast-state").textContent = stateLabel(state, progress);
    el.classList.toggle("done", state === "completed");
    el.classList.toggle("fail", state === "failed");
    if (state === "completed" || state === "failed" || state === "canceled") {
      setTimeout(() => { el.remove(); toasts.delete(id); }, 4000);
    }
  }

  function stateLabel(state, progress) {
    switch (state) {
      case "downloading": return `${Math.round((progress || 0) * 100)}%`;
      case "completed": return msg("state_done");
      case "failed": return msg("state_failed");
      case "queued": return msg("state_queued");
      case "paused": return msg("state_paused");
      default: return "";
    }
  }

  function escapeHtml(s) {
    return String(s).replace(/[&<>"']/g, (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  }

  return { update, setDownloadHandler, setAppOnline, toast };
})();

// --- Inline assets (SVG + CSS) so no extra files load in the page context ---

const CAT_SVG = `<svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true">
  <path fill="currentColor" d="M3 3l3.5 3A8 8 0 0 1 12 4a8 8 0 0 1 5.5 2L21 3l-1 6a8 8 0 1 1-16 0L3 3z"/>
  <circle cx="9" cy="12" r="1.4" fill="#1c1c1e"/><circle cx="15" cy="12" r="1.4" fill="#1c1c1e"/>
</svg>`;
const CAT_SVG_SM = CAT_SVG.replace('width="22" height="22"', 'width="16" height="16"');

const CSS = `
:host { all: initial; }
.purr-fab {
  position: fixed; right: 24px; top: 80px; z-index: 2147483647;
  width: 54px; height: 54px; border: none; cursor: pointer; padding: 0;
  background: transparent; color:#fff;
  display:flex; align-items:center; justify-content:center;
  transition: transform .15s ease;
  font-family: -apple-system, system-ui, sans-serif;
}
.purr-fab img { filter: drop-shadow(0 2px 5px rgba(0,0,0,.4)); }
.purr-fab:hover { transform: scale(1.12); }
.purr-fab.offline { filter: grayscale(.7); opacity:.85; }
.purr-badge {
  position:absolute; top:-4px; right:-4px; min-width:18px; height:18px; padding:0 4px;
  background:#e5504d; color:#fff; border-radius:9px; font-size:11px; font-weight:700;
  display:flex; align-items:center; justify-content:center; border:2px solid #fff;
}
.purr-panel {
  position: fixed; right: 24px; top: 144px; z-index: 2147483647; width: 320px;
  max-height: 60vh; overflow:auto; background: rgba(255,255,255,.98);
  color:#1c1c1e; border-radius: 14px; box-shadow: 0 12px 40px rgba(0,0,0,.28);
  backdrop-filter: blur(20px); font-family: -apple-system, system-ui, sans-serif;
  border:1px solid rgba(0,0,0,.06); color-scheme: light;
}
/* Panel always white — no dark-mode override. */
.purr-head { display:flex; align-items:center; gap:8px; padding:12px 14px; font-size:15px;
  border-bottom:1px solid rgba(0,0,0,.08); }
.purr-count { margin-inline-start:auto; background:#f58c29; color:#fff; border-radius:10px;
  padding:1px 8px; font-size:12px; font-weight:700; }
.purr-list { padding:6px; }
.purr-video { padding:10px; border-radius:10px; }
.purr-video + .purr-video { border-top:1px solid rgba(0,0,0,.06); }
.purr-video-title { font-size:13px; font-weight:600; line-height:1.3; }
.purr-video-sub { font-size:11px; opacity:.6; margin-top:2px; }
.purr-qualities { display:flex; flex-wrap:wrap; gap:6px; margin-top:8px; }
.purr-q { font-size:12px; padding:5px 10px; border-radius:8px; border:none; cursor:pointer;
  background: rgba(245,140,41,.14); color:#c96a12; font-weight:600; transition: background .12s; }
.purr-q:hover { background: rgba(245,140,41,.28); }
.purr-q-hit { background:#f58c29 !important; color:#fff !important; }
.purr-empty, .purr-offline { padding:18px; text-align:center; font-size:13px; opacity:.75; }
.purr-offline span { display:block; font-size:11px; opacity:.7; margin-top:6px; }
.purr-toasts { position: fixed; right:24px; top:150px; z-index:2147483646;
  display:flex; flex-direction:column; gap:8px; align-items:flex-end; pointer-events:none; }
.purr-toast { width:260px; background: rgba(40,40,42,.96); color:#fff; border-radius:12px;
  padding:10px 12px; box-shadow:0 8px 24px rgba(0,0,0,.3); font-family:-apple-system,system-ui,sans-serif; }
.purr-toast-title { font-size:12px; font-weight:600; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }
.purr-bar { height:5px; background: rgba(255,255,255,.18); border-radius:3px; margin:7px 0 4px; overflow:hidden; }
.purr-bar-fill { height:100%; width:0%; background:#f58c29; border-radius:3px; transition: width .25s ease; }
.purr-toast.done .purr-bar-fill { background:#4ecb78; }
.purr-toast.fail .purr-bar-fill { background:#e5504d; }
.purr-toast-state { font-size:11px; opacity:.75; }
`;
