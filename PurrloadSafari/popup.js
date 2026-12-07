// Purrload — popup logic. Talks to the background worker only.

const msg = (key, subs) => {
  try { return purrBrowser.i18n.getMessage(key, subs) || key; } catch { return key; }
};

let tab = "downloads";
let pollTimer = null;

document.addEventListener("DOMContentLoaded", () => {
  localizeStatic();
  document.querySelectorAll(".pp-tab").forEach((b) => {
    b.addEventListener("click", () => {
      tab = b.dataset.tab;
      document.querySelectorAll(".pp-tab").forEach((x) => x.classList.toggle("active", x === b));
      refresh();
    });
  });
  document.getElementById("pp-open").addEventListener("click", (e) => {
    e.preventDefault();
    // Reveal the folder via any completed item, else no-op.
    send({ type: "listDownloads" }).then((r) => {
      const done = (r.data || []).find((d) => d.filePath);
      if (done) send({ type: "control", action: "reveal", id: done.id });
    });
  });

  refresh();
  pollTimer = setInterval(refresh, 1000);
});

window.addEventListener("unload", () => clearInterval(pollTimer));

function send(message) {
  return new Promise((resolve) => {
    purrBrowser.runtime.sendMessage(message).then(resolve).catch(() => resolve({ ok: false }));
  });
}

async function refresh() {
  const ping = await send({ type: "ping" });
  const online = !!(ping && ping.online);
  document.getElementById("pp-status").className = "pp-status " + (online ? "online" : "offline");
  document.getElementById("pp-status").textContent = online ? msg("state_ready") : msg("state_offline");
  document.getElementById("pp-offline").hidden = online;

  if (!online) { document.getElementById("pp-list").innerHTML = ""; return; }

  const resp = tab === "downloads"
    ? await send({ type: "listDownloads" })
    : await send({ type: "listHistory" });
  render(resp.data || []);
}

function render(items) {
  const list = document.getElementById("pp-list");
  const active = tab === "downloads" ? items.filter((d) => d.state !== "completed") : items;
  document.getElementById("pp-count").textContent =
    active.length ? msg("count_items", String(active.length)) : "";

  if (!active.length) {
    list.innerHTML = `<div class="pp-empty">${msg(tab === "downloads" ? "empty_downloads" : "empty_history")}</div>`;
    return;
  }

  const clearBar = (tab === "history")
    ? `<button id="pp-clear" class="pp-clear">${msg("history_clear")}</button>` : "";
  list.innerHTML = clearBar + active.map(rowHtml).join("");

  const clearBtn = document.getElementById("pp-clear");
  if (clearBtn) clearBtn.addEventListener("click", async () => {
    await send({ type: "clearHistory" });
    refresh();
  });

  list.querySelectorAll("[data-act]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      await send({ type: "control", action: btn.dataset.act, id: btn.dataset.id });
      refresh();
    });
  });
  list.querySelectorAll("[data-del]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      await send({ type: "deleteHistoryItem", id: btn.dataset.del });
      refresh();
    });
  });
}

function rowHtml(d) {
  const pct = Math.round((d.progress || 0) * 100);
  const controls = controlsFor(d);
  return `
    <div class="pp-item ${d.state}">
      <div class="pp-item-top">
        <span class="pp-dot ${d.state}"></span>
        <span class="pp-item-title" title="${escapeAttr(d.title)}">${escapeHtml(d.title)}</span>
        <span class="pp-q">${(d.quality || "").toUpperCase()}</span>
      </div>
      ${d.state === "downloading" || d.state === "paused"
        ? `<div class="pp-bar"><div class="pp-bar-fill" style="width:${pct}%"></div></div>
           <div class="pp-meta">${metaLine(d)}</div>` : ""}
      ${d.state === "failed" && d.error ? `<div class="pp-err">${escapeHtml(d.error)}</div>` : ""}
      <div class="pp-actions">${controls}</div>
    </div>`;
}

function controlsFor(d) {
  const b = (act, label) => `<button data-act="${act}" data-id="${d.id}">${msg(label)}</button>`;
  const del = tab === "history"
    ? `<button class="pp-del" data-del="${d.id}">${msg("history_delete")}</button>`
    : `<button class="pp-del" data-act="remove" data-id="${d.id}">${msg("history_delete")}</button>`;
  switch (d.state) {
    case "downloading":
    case "queued":   return b("pause", "action_pause") + del;
    case "paused":   return b("resume", "action_resume") + del;
    case "failed":   return b("retry", "action_retry") + del;
    case "completed":return b("reveal", "action_open_folder") + del;
    case "canceled": return b("retry", "action_retry") + del;
    default: return del;
  }
}

function metaLine(d) {
  const parts = [msg("state_downloading")];
  parts.push(`${Math.round((d.progress || 0) * 100)}%`);
  if (d.speedBytesPerSec) parts.push(`${fmtBytes(d.speedBytesPerSec)}/s`);
  return parts.join(" · ");
}

function fmtBytes(n) {
  if (!n) return "0 B";
  const u = ["B", "KB", "MB", "GB"]; let i = 0; let x = n;
  while (x >= 1024 && i < u.length - 1) { x /= 1024; i++; }
  return `${x.toFixed(x < 10 && i > 0 ? 1 : 0)} ${u[i]}`;
}
function fmtEta(s) {
  const m = Math.floor(s / 60), sec = s % 60;
  return m ? `${m}m ${sec}s` : `${sec}s`;
}

function localizeStatic() {
  document.querySelectorAll("[data-i18n]").forEach((el) => {
    const t = msg(el.dataset.i18n);
    if (t) el.textContent = t;
  });
  // Force English + left-to-right so the UI is consistent for everyone.
  document.documentElement.lang = "en";
  document.documentElement.dir = "ltr";
}

function escapeHtml(s) {
  return String(s || "").replace(/[&<>"']/g, (c) =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}
function escapeAttr(s) { return escapeHtml(s).replace(/"/g, "&quot;"); }
