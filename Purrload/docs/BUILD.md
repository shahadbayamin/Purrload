# Building & Running Purrload

## Prerequisites

* macOS 14 (Sonoma) or later
* Xcode 15+ (`xcode-select --install` for the command-line tools too)
* An Apple Developer account only if you want to code-sign/notarize for
  distribution. For local dev, a free personal team is enough.

No need to install `yt-dlp` or `ffmpeg` yourself — the app fetches them on first
launch into `~/Library/Application Support/Purrload/bin`.

---

## 1. Desktop app

### Option A — Swift Package (fastest for dev)

```bash
cd DesktopApp
swift run Purrload
```

This builds and launches the menu-bar app from the command line. Good for
iterating on the server/engine. (SwiftUI menu-bar apps run fine from SPM on
macOS 13+.)

### Option B — Xcode app bundle (for a real .app / distribution)

1. `open DesktopApp/Package.swift` in Xcode (File ▸ Open).
2. Select the **Purrload** scheme, choose *My Mac*, and Run.
3. To produce a signed `.app`: Product ▸ Archive, then distribute. Ensure the
   target's *Signing & Capabilities* has:
   * **App Sandbox**: for full site coverage you may keep the sandbox **off**
     during development (the engine writes to `~/Downloads` and runs child
     processes). For the App Store you'd add the *User Selected File* +
     *Downloads folder* entitlements and bundle the binaries inside the app.
   * **Hardened Runtime** + *Allow Execution of JIT/unsigned executables* is
     **not** needed; `yt-dlp`/`ffmpeg` are signed static binaries fetched at
     runtime. For notarized distribution, bundle pre-signed copies in
     `Contents/Resources/bin` and point `DependencyManager` at them.

The app has `LSUIElement = true` (see `Info.plist` in `Sources/Purrload/Support`)
so it launches into the **menu bar** with no dock icon. Click the cat icon to
open the popover.

---

## 2. Chrome extension

1. Visit `chrome://extensions`.
2. Toggle **Developer mode** (top-right).
3. Click **Load unpacked** and select the `Extensions/chrome` folder.
4. Pin the Purrload icon. Open any page with a video; the ⬇ button appears.

`Extensions/chrome` already contains a full copy of the shared logic, so it
loads as-is.

---

## 3. Safari extension

Safari Web Extensions must be packaged inside a macOS app. Use Apple's converter:

```bash
xcrun safari-web-extension-converter Extensions/safari \
    --app-name "Purrload for Safari" \
    --bundle-identifier com.purrload.safari \
    --macos-only --no-open
```

Then:

1. Open the generated Xcode project.
2. Build & run the container app once.
3. Safari ▸ Settings ▸ Extensions ▸ enable **Purrload**.
4. Safari ▸ Settings ▸ Advanced ▸ *Show features for web developers*, then
   Develop ▸ *Allow Unsigned Extensions* (needed for local dev builds).

> The converter copies `Extensions/safari` into the generated project. If you
> change the extension source, re-run the converter or copy the files into the
> project's `Resources` folder.

### Keeping Safari & Chrome in sync

Both `Extensions/safari/Resources` and `Extensions/chrome` include identical
copies of the files in `Extensions/shared`. A helper script keeps them aligned:

```bash
./Extensions/sync-shared.sh
```

---

## First-run flow the user sees

1. Launch Purrload → cat icon in menu bar → "Setting things up…" while
   `yt-dlp`/`ffmpeg` download (one-time, progress shown).
2. Enable the Safari or Chrome extension.
3. Browse to a video, click ⬇, pick a quality, done — the download runs in the
   background and survives closing the tab.

## Troubleshooting

* **Extension says "Purrload app not running"** → launch the app; the extension
  polls `GET /ping` and reconnects automatically.
* **Port 47828 in use** → change `Constants.port` in the Swift app and
  `PURRLOAD_PORT` in `Extensions/shared/config.js` to the same value.
* **yt-dlp download blocked by firewall** → the app retries; you can also drop
  binaries manually into `~/Library/Application Support/Purrload/bin`.
