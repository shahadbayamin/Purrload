# Purrload Browser Extensions

Two targets, one codebase.

```
Extensions/
├── shared/            ← EDIT HERE. Canonical source for both browsers.
│   ├── config.js        port + quality presets + cross-browser namespace
│   ├── api-client.js    localhost API client (fetch + streaming SSE)
│   ├── detector.js      finds <video>, sources, HLS, known sites
│   ├── ui.js            floating button + quality menu + toasts (Shadow DOM)
│   ├── content.js       content-script orchestrator
│   ├── background.js    service worker: all networking + live progress
│   ├── popup.{html,js,css}
│   ├── _locales/{en,ar}/messages.json
│   └── icons/
├── chrome/            ← Chrome MV3 (manifest.json + synced copies)
├── safari/Resources/  ← Safari Web Extension resources (manifest.json + copies)
└── sync-shared.sh     copies shared/* into both targets
```

Run `./sync-shared.sh` after editing anything in `shared/`. The two
`manifest.json` files are maintained per-browser and never overwritten.

## Why networking lives in the background worker

Content scripts run in the **page's** origin. On an `https://` page, calling
`http://127.0.0.1:47828` is *mixed content* and browsers block it. The
background service worker runs in the **extension** origin, which is allowed to
reach localhost (with `host_permissions`). So:

* `content.js` only detects videos and renders UI.
* It forwards download requests to `background.js` via `runtime` messaging.
* `background.js` performs every localhost call and streams progress back.

Service workers also have no `EventSource`, so live progress uses a manual
`fetch`-based SSE reader (`api-client.js → subscribeEvents`).

## Loading for development

* **Chrome** — `chrome://extensions` → Developer mode → *Load unpacked* →
  select `chrome/`.
* **Safari** — `xcrun safari-web-extension-converter safari/` then build the
  generated app. See `../docs/BUILD.md`.

Both require the **Purrload desktop app** to be running; the extension shows an
"app is not running" state until it can reach the local server.
