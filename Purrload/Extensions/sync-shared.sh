#!/usr/bin/env bash
# Copies the canonical shared extension source into both browser targets.
# Run after editing anything in Extensions/shared/.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED="$HERE/shared"
CHROME="$HERE/chrome"
SAFARI="$HERE/safari/Resources"

# Files that are identical across browsers (everything except manifest.json).
FILES=(config.js api-client.js detector.js ui.js content.js background.js
       popup.html popup.js popup.css)

for TARGET in "$CHROME" "$SAFARI"; do
  mkdir -p "$TARGET/icons" "$TARGET/_locales"
  for f in "${FILES[@]}"; do
    cp "$SHARED/$f" "$TARGET/$f"
  done
  cp -R "$SHARED/_locales/." "$TARGET/_locales/"
  cp -R "$SHARED/icons/." "$TARGET/icons/"
  echo "Synced shared → $TARGET"
done

echo "Done. (manifest.json is maintained per-browser and left untouched.)"
