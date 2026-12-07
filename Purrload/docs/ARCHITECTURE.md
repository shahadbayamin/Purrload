# Purrload Architecture

## Components

1. **Browser extension (Safari / Chrome)** — a *thin client*.
   * `content.js` scans the DOM for `<video>` elements, `<source>` children,
     HLS/DASH manifests referenced on the page, and known site patterns
     (YouTube, Vimeo, etc.). It injects a floating **⬇ Purrload** button and a
     popup menu.
   * `api-client.js` performs the ping handshake and talks to the desktop app
     over `127.0.0.1:47828`.
   * `background.js` (service worker in Chrome, background page in Safari)
     centralizes app connectivity and badge state.
   * The extension **never downloads anything itself** — it only detects and
     forwards requests. This keeps downloads alive after the tab closes.

2. **Desktop app (native macOS, Swift/SwiftUI)** — the *engine*.
   * Runs as a **menu-bar / background agent** (`LSUIElement = true`). No dock
     icon by default; a cat icon lives in the menu bar.
   * **`LocalServer`** — an HTTP/1.1 + SSE server built on Apple's `Network`
     framework (no third-party dependency). Implements `docs/LOCAL_API.md`.
   * **`DependencyManager`** — on first launch, downloads static `yt-dlp` and
     `ffmpeg` binaries into Application Support, verifies them, and keeps them
     updated. No Terminal required.
   * **`YTDLPRunner`** — wraps a `yt-dlp` child `Process`, maps quality presets
     to `-f` format selectors, and parses `--newline` progress output.
   * **`DownloadManager`** — an `actor` that owns the queue, concurrency limit,
     pause/resume/retry/cancel, duplicate detection, and persistence.
   * **`HistoryStore` / `SettingsStore`** — JSON-backed persistence in
     Application Support / `UserDefaults`.
   * **SwiftUI UI** — a menu-bar popover plus windows for Downloads, History,
     and Settings, with light/dark/system themes and English + Arabic (RTL).

## Data flow: a download

```
user clicks ⬇  ──▶ content.js gathers {url,title,pageUrl,headers}
              ──▶ api-client POST /formats     ──▶ app runs `yt-dlp -F`, returns qualities
menu shows qualities
user picks 1080p ──▶ api-client POST /download ──▶ DownloadManager enqueues, returns task
                                                    YTDLPRunner spawns yt-dlp
app emits SSE `progress` ◀── extension badge + popup update live
yt-dlp finishes ──▶ file in ~/Downloads, SSE `completed`, native notification
```

## Why native app + yt-dlp (not in-browser)

* Browsers can't reliably stitch HLS/DASH segments or mux audio+video; `yt-dlp`
  + `ffmpeg` do this robustly across thousands of sites.
* A background process keeps downloading after the tab/browser closes.
* One engine serves both Safari and Chrome with identical behavior.

## Concurrency & reliability

* `DownloadManager` is a Swift `actor`; all mutations are serialized, avoiding
  data races. UI observes an `@MainActor` view-model updated via an
  `AsyncStream`.
* Configurable max simultaneous downloads (default 3); the rest wait in queue.
* Partial downloads use `yt-dlp --continue`; **resume** relaunches with the same
  output template so `.part` files are reused. **Retry** re-enqueues with
  exponential backoff.
* Duplicate detection hashes `url + quality`; if an identical active/completed
  item exists the user is warned before re-downloading.

## Persistence layout

```
~/Library/Application Support/Purrload/
├── bin/            yt-dlp, ffmpeg (managed binaries)
├── state.json      active queue snapshot (crash recovery)
├── history.json    completed/failed history
└── logs/           per-download yt-dlp logs
```

## Threat model (brief)

The only attack surface is the localhost server. Mitigations: loopback binding,
per-launch token handshake, `Origin` allowlist, CORS restricted to extension
origins, and the download engine running as a constrained child process with an
explicit output directory. See `docs/LOCAL_API.md`.
