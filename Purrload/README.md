# 🐱 Purrload — Smart Browser Video Downloader

Purrload lets you download videos from almost any website with a single click.
It pairs a **native macOS menu-bar app** (the download engine, powered by
[`yt-dlp`](https://github.com/yt-dlp/yt-dlp)) with **Safari and Chrome browser
extensions** that detect playable videos on the current page and hand them off
to the app for background downloading.

```
┌──────────────┐   localhost HTTP    ┌────────────────────────┐
│  Browser      │  ───────────────▶  │  Purrload (macOS app)   │
│  extension    │   127.0.0.1:47828   │  • local HTTP server    │
│  • detect     │  ◀───────────────  │  • yt-dlp engine        │
│  • ⬇ button   │    progress (SSE)   │  • download manager     │
└──────────────┘                     │  • menu-bar UI          │
                                      └────────────────────────┘
```

## Repository layout

```
Purrload/
├── README.md                  ← you are here
├── docs/
│   ├── ARCHITECTURE.md         High-level design & data flow
│   ├── LOCAL_API.md            The localhost HTTP contract every component shares
│   └── BUILD.md                How to build/run app + both extensions
├── DesktopApp/                 Native macOS app (Swift / SwiftUI, menu-bar)
│   ├── Package.swift
│   └── Sources/Purrload/...
├── Extensions/
│   ├── shared/                 Detection + API-client logic shared by both browsers
│   ├── safari/                 Safari Web Extension resources (+ Xcode wrapper notes)
│   └── chrome/                 Chrome Manifest V3 extension
└── LICENSE.txt
```

## Quick start (developer)

1. **Desktop app** — open `DesktopApp` in Xcode (or `swift run` for a headless
   dev build), then build & run. On first launch it downloads `yt-dlp` and
   `ffmpeg` into `~/Library/Application Support/Purrload/bin`. See
   [`docs/BUILD.md`](docs/BUILD.md).
2. **Chrome** — go to `chrome://extensions`, enable *Developer mode*, click
   *Load unpacked*, and select `Extensions/chrome`.
3. **Safari** — Safari extensions must be wrapped in an app. Run
   `xcrun safari-web-extension-converter Extensions/safari` and build the
   generated project, or follow [`docs/BUILD.md`](docs/BUILD.md).
4. Visit any page with a video → click the floating **⬇ Purrload** button →
   pick a quality → it downloads in the background.

## Feature coverage

| Area | Status in this codebase |
|------|-------------------------|
| HTML5 `<video>` + embedded/HLS detection | ✅ content script |
| YouTube video / audio / subtitles / thumbnail | ✅ via yt-dlp |
| Floating download button + menu | ✅ Safari & Chrome |
| Localhost app ↔ extension bridge | ✅ HTTP + SSE |
| Download manager (progress/speed/ETA/pause/resume/retry/cancel) | ✅ Swift engine |
| Queue, batch, playlists, duplicate detection | ✅ engine |
| History, metadata, filename suggestion | ✅ engine |
| Settings (folder, quality, theme, language, autostart, notifications) | ✅ SwiftUI |
| Arabic + English (RTL) | ✅ localized |
| Auto dependency install, no Terminal needed | ✅ DependencyManager |

## ⚠️ Legal note

Purrload is a general-purpose downloader. Downloading copyrighted content may
violate a site's Terms of Service or local law. **Only download videos you own,
that are in the public domain, that are offered under a permissive licence, or
where you have the rights-holder's permission.** YouTube downloading in
particular is restricted by YouTube's Terms of Service; enable it only where
legally permitted. You are responsible for how you use this software.

## Status of this deliverable

This is a complete, buildable source codebase. It has **not** been compiled,
code-signed, or notarized inside the environment it was generated in — you build
it locally with Xcode. See `docs/BUILD.md` for exact steps and prerequisites.
