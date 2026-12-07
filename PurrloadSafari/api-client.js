// Purrload — API client for the desktop app's localhost server.
// Implements the contract in docs/LOCAL_API.md. Used by both the content
// script and the popup.

const PurrloadAPI = (() => {
  let token = null;

  async function request(path, { method = "GET", body = null, headers = {} } = {}) {
    const opts = {
      method,
      headers: { ...headers },
      // localhost server; no cookies needed
    };
    if (token) opts.headers["X-Purrload-Token"] = token;
    if (body != null) {
      opts.headers["Content-Type"] = "application/json";
      opts.body = JSON.stringify(body);
    }
    const res = await fetch(`${PURRLOAD_BASE}${path}`, opts);
    const text = await res.text();
    const data = text ? JSON.parse(text) : null;
    if (!res.ok) {
      const msg = data?.error?.message || `HTTP ${res.status}`;
      const err = new Error(msg);
      err.status = res.status;
      err.duplicate = res.headers.get("X-Purrload-Duplicate") === "true";
      throw err;
    }
    return { data, headers: res.headers };
  }

  // Ping + pairing. Caches the token for subsequent calls.
  async function ping() {
    const { data } = await request("/ping");
    token = data.token;
    return data; // { app, version, status, token, downloadsDir }
  }

  async function ensurePaired() {
    if (!token) await ping();
    return token;
  }

  async function isRunning() {
    try { await ping(); return true; } catch { return false; }
  }

  async function getFormats(url) {
    await ensurePaired();
    const { data } = await request("/formats", { method: "POST", body: { url } });
    return data; // FormatsResponse
  }

  async function startDownload(req) {
    await ensurePaired();
    const { data, headers } = await request("/download", { method: "POST", body: req });
    return { download: data, duplicate: headers.get("X-Purrload-Duplicate") === "true" };
  }

  async function listDownloads() {
    await ensurePaired();
    const { data } = await request("/downloads");
    return data.downloads || [];
  }

  async function listHistory() {
    await ensurePaired();
    const { data } = await request("/history");
    return data.history || [];
  }

  async function clearHistory() {
    await ensurePaired();
    await request("/history/clear", { method: "POST" });
  }

  async function deleteHistoryItem(id) {
    await ensurePaired();
    await request(`/history/${id}/delete`, { method: "POST" });
  }

  const control = {
    pause:  (id) => request(`/downloads/${id}/pause`,  { method: "POST" }).then(r => r.data),
    resume: (id) => request(`/downloads/${id}/resume`, { method: "POST" }).then(r => r.data),
    retry:  (id) => request(`/downloads/${id}/retry`,  { method: "POST" }).then(r => r.data),
    cancel: (id) => request(`/downloads/${id}/cancel`, { method: "POST" }).then(r => r.data),
    reveal: (id) => request(`/downloads/${id}/reveal`, { method: "POST" }).then(r => r.data),
    remove: (id) => request(`/downloads/${id}/remove`, { method: "POST" }).then(r => r.data),
  };

  // Subscribe to Server-Sent Events using `fetch` streaming so it works inside
  // MV3 service workers (which have no `EventSource`). `onEvent(name, payload)`
  // fires per event. Returns an AbortController to stop the stream.
  function subscribeEvents(onEvent, onError) {
    const controller = new AbortController();
    (async () => {
      try {
        const res = await fetch(`${PURRLOAD_BASE}/events`, {
          headers: { Accept: "text/event-stream" },
          signal: controller.signal,
        });
        if (!res.ok || !res.body) throw new Error(`SSE ${res.status}`);
        const reader = res.body.getReader();
        const decoder = new TextDecoder();
        let buffer = "";
        while (true) {
          const { value, done } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });
          let idx;
          // Frames are separated by a blank line.
          while ((idx = buffer.indexOf("\n\n")) !== -1) {
            const frame = buffer.slice(0, idx);
            buffer = buffer.slice(idx + 2);
            let name = "message", data = "";
            frame.split("\n").forEach((line) => {
              if (line.startsWith("event:")) name = line.slice(6).trim();
              else if (line.startsWith("data:")) data += line.slice(5).trim();
            });
            if (data) { try { onEvent(name, JSON.parse(data)); } catch { /* ignore */ } }
          }
        }
      } catch (e) {
        if (!controller.signal.aborted && onError) onError(e);
      }
    })();
    return controller;
  }

  return {
    ping, ensurePaired, isRunning, getFormats, startDownload,
    listDownloads, listHistory, clearHistory, deleteHistoryItem,
    control, subscribeEvents,
    get token() { return token; },
  };
})();

if (typeof module !== "undefined") module.exports = PurrloadAPI;
