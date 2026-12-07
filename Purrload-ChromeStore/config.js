// Purrload — shared configuration.
// If you change the port, also change Constants.port in the Swift app.
const PURRLOAD_PORT = 47828;
const PURRLOAD_BASE = `http://127.0.0.1:${PURRLOAD_PORT}`;

// Quality presets shown in the download menu (value must match Swift `Quality`).
const PURRLOAD_QUALITIES = [
  { value: "best",  labelKey: "quality_best" },
  { value: "4k",    labelKey: "quality_4k" },
  { value: "1440p", labelKey: "quality_1440" },
  { value: "1080p", labelKey: "quality_1080" },
  { value: "720p",  labelKey: "quality_720" },
  { value: "480p",  labelKey: "quality_480" },
  { value: "360p",  labelKey: "quality_360" },
  { value: "audio", labelKey: "quality_audio" },
];

// Poll interval (ms) for checking whether the desktop app is running.
const PURRLOAD_PING_INTERVAL = 5000;

// Cross-browser API namespace (Safari + Firefox use `browser`, Chrome `chrome`).
const purrBrowser = (typeof browser !== "undefined") ? browser : chrome;

if (typeof module !== "undefined") {
  module.exports = { PURRLOAD_PORT, PURRLOAD_BASE, PURRLOAD_QUALITIES, PURRLOAD_PING_INTERVAL };
}
