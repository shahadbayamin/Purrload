// Purrload — background service worker / page.
// ALL localhost calls happen here (extension origin), never in content scripts,
// to avoid mixed-content blocking on https pages. Content scripts and the popup
// talk to this worker over runtime ports/messages.

// In Chrome MV3 the service worker loads these via importScripts (see manifest).
// In Safari the background is a page that includes them via <script> tags.
if (typeof importScripts === "function") {
  try { importScripts("config.js", "api-client.js"); } catch (e) { /* Safari: script tags */ }
}

const ports = new Set();          // connected content-script / popup ports
let appOnline = false;
let sseController = null;

// --- App connectivity ------------------------------------------------------

async function refreshOnline() {
  const online = await PurrloadAPI.isRunning();
  if (online !== appOnline) {
    appOnline = online;
    broadcast({ type: "status", online });
    updateBadge();
    if (online) startSSE(); else stopSSE();
  }
  return online;
}

function updateBadge() {
  try {
    purrBrowser.action.setBadgeBackgroundColor({ color: appOnline ? "#f58c29" : "#8e8e93" });
  } catch { /* action API name differs on some browsers */ }
}

function setBadgeCount(n) {
  try {
    purrBrowser.action.setBadgeText({ text: n > 0 ? String(n) : "" });
  } catch { /* ignore */ }
}

// --- Live progress stream --------------------------------------------------

function startSSE() {
  stopSSE();
  sseController = PurrloadAPI.subscribeEvents(
    (name, payload) => {
      broadcast({ type: "event", name, payload });
      if (name === "added" || name === "completed" || name === "failed" || name === "removed") {
        refreshCount();
      }
    },
    () => { appOnline = false; broadcast({ type: "status", online: false }); }
  );
}
function stopSSE() { if (sseController) { sseController.abort(); sseController = null; } }

async function refreshCount() {
  try {
    const list = await PurrloadAPI.listDownloads();
    const active = list.filter((d) => d.state === "downloading" || d.state === "queued").length;
    setBadgeCount(active);
  } catch { setBadgeCount(0); }
}

// --- Messaging -------------------------------------------------------------

function broadcast(msg) {
  for (const p of ports) { try { p.postMessage(msg); } catch { /* closed */ } }
}

purrBrowser.runtime.onConnect.addListener((port) => {
  ports.add(port);
  port.postMessage({ type: "status", online: appOnline });
  port.onDisconnect.addListener(() => ports.delete(port));
  // Handle download requests over the PORT (Safari-reliable path).
  port.onMessage.addListener(async (msg) => {
    if (!msg || msg.type !== "download") return;
    try {
      const res = await PurrloadAPI.startDownload(msg.request);
      refreshCount();
      if (res && res.duplicate) {
        port.postMessage({ type: "downloadError", message: "Already downloaded / in progress" });
      }
    } catch (e) {
      port.postMessage({ type: "downloadError", message: String(e && e.message || e) });
    }
  });
});

// Request/response style messages (from content or popup).
purrBrowser.runtime.onMessage.addListener((message, sender, sendResponse) => {
  (async () => {
    try {
      switch (message.type) {
        case "ping":
          sendResponse({ online: await refreshOnline() });
          break;
        case "getFormats":
          sendResponse({ ok: true, data: await PurrloadAPI.getFormats(message.url) });
          break;
        case "download": {
          const result = await PurrloadAPI.startDownload(message.request);
          sendResponse({ ok: true, ...result });
          break;
        }
        case "listDownloads":
          sendResponse({ ok: true, data: await PurrloadAPI.listDownloads() });
          break;
        case "listHistory":
          sendResponse({ ok: true, data: await PurrloadAPI.listHistory() });
          break;
        case "clearHistory":
          await PurrloadAPI.clearHistory();
          sendResponse({ ok: true });
          break;
        case "deleteHistoryItem":
          await PurrloadAPI.deleteHistoryItem(message.id);
          sendResponse({ ok: true });
          break;
        case "control": {
          const fn = PurrloadAPI.control[message.action];
          sendResponse({ ok: true, data: fn ? await fn(message.id) : null });
          break;
        }
        default:
          sendResponse({ ok: false, error: "unknown_message" });
      }
    } catch (e) {
      sendResponse({ ok: false, error: e.message, status: e.status, duplicate: e.duplicate });
    }
  })();
  return true; // keep the message channel open for async sendResponse
});

// --- Optional media sniffing ----------------------------------------------
// Non-blocking observation of media requests; forwards direct media URLs to
// the originating tab's content script so it can offer them for download.
try {
  purrBrowser.webRequest.onBeforeRequest.addListener(
    (details) => {
      if (details.tabId < 0) return;
      if (!/\.(m3u8|mpd|mp4|webm|m4v)(\?|$)/i.test(details.url)) return;
      purrBrowser.tabs.sendMessage(details.tabId, { type: "sniffed", url: details.url })
        .catch(() => {});
    },
    { urls: ["<all_urls>"], types: ["media", "xmlhttprequest", "other"] }
  );
} catch { /* webRequest may be unavailable; detection still works via DOM */ }

// --- Startup + polling -----------------------------------------------------

refreshOnline();
setInterval(refreshOnline, PURRLOAD_PING_INTERVAL);
