# 🐱 Purrload — Smart Browser Video Downloader

Download videos from almost any website with a single click.

Purrload combines a **macOS menu bar application (download engine)** with **Safari and Chrome browser extensions** that detect videos on web pages and send them to the application for background downloading.

---

## ▶️ Quick Start (Without Opening Xcode)

1. Double-click **`Build Purrload.command`**. On the first launch, right-click and select **Open** if a security warning appears.
2. The application automatically builds, installs in **`/Applications`**, and launches.
3. Set up your browser extension:
   - **Safari:** Enable **Develop → Allow Unsigned Extensions**, then enable Purrload in **Settings → Extensions**.
   - **Chrome:** Click **"Set up the Chrome extension"** in the application window.

> The build runs from the command line, so you do not need to open the Xcode interface. Depending on the build requirements, a full Xcode installation may still be necessary.

---

## 📂 Project Structure

Each folder serves a specific purpose — there are no duplicates.

| Folder / File | Purpose |
|---|---|
| **`Purrload/`** | Source code and download engine (`DesktopApp` written in Swift, powered by yt-dlp). Responsible for the actual video downloads. |
| **`PurrloadXcode/`** | Xcode project that builds the macOS application and Safari extension. |
| **`PurrloadSafari/`** | Browser extension files (JavaScript and manifest), used by PurrloadXcode during the build process and shared with Chrome. |
| **`Build Purrload.command`** | Double-click script that automatically builds and installs the Release version. |
| **`Purrload-ChromeStore.zip`** | Packaged Chrome extension, ready for submission to the Chrome Web Store. |

> ⚠️ All three folders (`Purrload`, `PurrloadXcode`, and `PurrloadSafari`) are interconnected and essential. Do not delete or rename any of them.

---

## ❓ Why Is the Project Structured This Way?

- **Why are the extension files separated (`PurrloadSafari`)?** To maintain a single codebase for both Safari and Chrome instead of duplicating code for each browser. Xcode packages the extension for Safari.
- **What is the purpose of the `Purrload` folder?** It contains the download engine that handles the actual video downloads using yt-dlp. The browser extension detects videos and sends download requests, while the engine executes them. Without it, downloads cannot be performed.

---

## 🔗 How It Works (Architecture)

```mermaid
flowchart TD
    A["Browser Extension — PurrloadSafari"] -->|Detects videos| B["macOS Application — PurrloadXcode"]
    B -->|Sends download requests| C["Download Engine — Purrload/DesktopApp"]
    C --> D["yt-dlp and ffmpeg"]
    C --- E["localhost:47828"]
```

---

## 🧰 Tech Stack

- Swift
- SwiftUI
- JavaScript
- WebExtensions (Manifest V3)
- HTTP/SSE
- yt-dlp
- ffmpeg
- Xcode

---

## ✨ Features

- One-click video and audio downloads.
- Automatic detection of YouTube, HLS, and HTML5 videos.
- Download manager with progress tracking, download speed, pause/resume functionality, and download history.
- Automatic dependency installation (yt-dlp and ffmpeg) — no Terminal required.
- Native macOS menu bar application.
- Safari and Chrome browser extension support.
- Bilingual interface (Arabic and English) with RTL support.
- Background downloading.

---

*Purrload — Made with love 🐾 | The icon is inspired by my cat.*
