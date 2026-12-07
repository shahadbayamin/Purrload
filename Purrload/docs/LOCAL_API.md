# Purrload Local API

The desktop app runs an HTTP server bound to **`127.0.0.1:47828`** (loopback
only — never exposed to the network). Browser extensions are the clients.

## Security model

* The server **binds to `127.0.0.1`** only, so remote machines cannot reach it.
* Every request must present the header **`X-Purrload-Token`** (except
  `GET /ping`, which issues it, and `GET /events`, which is a browser
  `EventSource` that can't set headers and is guarded by the Origin allowlist
  only). The token is a
  random value generated on each app launch and exposed by `GET /ping`. Because
  only local software can read the loopback response, this pairs the extension
  to the running app and blocks trivial CSRF from arbitrary web pages that
  didn't perform the ping handshake.
* The server checks the `Origin` header against an allowlist of extension
  origins (`safari-web-extension://…`, `chrome-extension://…`) plus `null`
  (content-script/background contexts). Regular web-page origins are rejected.
* CORS is enabled for those origins only.

> This is defense-in-depth suitable for a localhost helper. It is **not** a
> substitute for OS sandboxing; the app also runs the download engine in a
> restricted child process.

## Conventions

* All bodies are JSON (`Content-Type: application/json`).
* Timestamps are ISO-8601 strings.
* IDs are UUID strings.
* Errors: `{ "error": { "code": "string", "message": "string" } }` with an
  appropriate 4xx/5xx status.

## Endpoints

### `GET /ping`
Health check + pairing. **Does not** require the token (it *provides* it).

```json
{
  "app": "Purrload",
  "version": "1.0.0",
  "status": "ok",
  "token": "9f2c…",          // include as X-Purrload-Token on later calls
  "downloadsDir": "/Users/me/Downloads"
}
```

### `POST /formats`
Return the qualities available for a URL (parsed from `yt-dlp -F`).

Request:
```json
{ "url": "https://example.com/watch?v=…" }
```
Response:
```json
{
  "title": "Some Video Title",
  "durationSeconds": 634,
  "thumbnail": "https://…/hq.jpg",
  "isPlaylist": false,
  "formats": [
    { "id": "137+140", "label": "1080p", "height": 1080, "ext": "mp4", "hasAudio": true, "filesize": 74123456 },
    { "id": "bestaudio", "label": "Audio only (m4a)", "height": null, "ext": "m4a", "hasAudio": true, "filesize": 6123456 }
  ]
}
```

### `POST /download`
Enqueue a download. Returns immediately with the created task.

Request:
```json
{
  "url": "https://example.com/watch?v=…",
  "pageUrl": "https://example.com/watch?v=…",
  "quality": "1080p",                 // 360p|480p|720p|1080p|1440p|4k|best|audio
  "audioFormat": "m4a",               // when quality == audio: mp3|m4a
  "title": "Optional detected title",
  "subtitles": true,
  "thumbnail": true,
  "headers": { "Referer": "https://example.com", "User-Agent": "…" },
  "isDirectMediaUrl": false           // true for a sniffed .mp4/.m3u8 URL
}
```
Response: a `Download` object (see below), status `queued`.

### `GET /downloads`
All active + queued downloads.
```json
{ "downloads": [ Download, … ] }
```

### `GET /downloads/{id}`
A single `Download`.

### Task control (all `POST`, empty body)
* `POST /downloads/{id}/pause`
* `POST /downloads/{id}/resume`
* `POST /downloads/{id}/retry`
* `POST /downloads/{id}/cancel`
* `POST /downloads/{id}/reveal` — open the file/folder in Finder.

Each returns the updated `Download`.

### `GET /history`
Completed + failed items (persisted).
```json
{ "history": [ Download, … ] }
```

### `GET /events`  (Server-Sent Events)
Streams progress. Each event:
```
event: progress
data: { "id": "…", "state": "downloading", "progress": 0.42,
        "speedBytesPerSec": 5242880, "etaSeconds": 37,
        "downloadedBytes": 31000000, "totalBytes": 74123456 }
```
Other event names: `added`, `stateChanged`, `completed`, `failed`, `removed`.

## The `Download` object

```json
{
  "id": "uuid",
  "url": "https://…",
  "pageUrl": "https://…",
  "title": "Video title",
  "filename": "Video title.mp4",
  "quality": "1080p",
  "state": "queued",         // queued|downloading|paused|completed|failed|canceled
  "progress": 0.0,           // 0..1
  "speedBytesPerSec": 0,
  "etaSeconds": null,
  "downloadedBytes": 0,
  "totalBytes": null,
  "filePath": null,          // set on completion
  "error": null,
  "createdAt": "2026-07-18T10:00:00Z",
  "completedAt": null,
  "thumbnail": "https://…",
  "durationSeconds": 634
}
```

Every component in this repo — the Swift server (`LocalServer.swift`,
`Models.swift`) and the JS API client (`Extensions/shared/api-client.js`) —
implements exactly this contract.
