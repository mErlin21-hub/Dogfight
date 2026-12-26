#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WEB_SRC="$ROOT_DIR/web"
AUDIO_SRC="$ROOT_DIR/PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio"
OUT_DIR="$ROOT_DIR/dist/web"
ITCH_STAGE="$ROOT_DIR/dist/itch-stage"
ZIP_OUT="$ROOT_DIR/dist/DogfightArena-Web-itch.zip"
COVER_OUT="$ROOT_DIR/dist/itch-cover-630x500.png"
BANNER_OUT="$ROOT_DIR/dist/itch-banner-960x240.png"

rm -rf "$OUT_DIR" "$ITCH_STAGE" "$ZIP_OUT"
mkdir -p "$OUT_DIR/audio" "$ITCH_STAGE/audio" "$ITCH_STAGE/src"

# 1. GitHub Pages bundle (landing page index.html + play.html + screenshots + audio)
cp -R "$WEB_SRC/"* "$OUT_DIR/"
cp "$AUDIO_SRC/"*.wav "$OUT_DIR/audio/"

# 2. itch.io iframe bundle (pure game only: play.html -> index.html, no landing page/screenshots)
cp "$WEB_SRC/play.html" "$ITCH_STAGE/index.html"
cp "$WEB_SRC/styles.css" "$ITCH_STAGE/styles.css"
cp "$WEB_SRC/favicon.svg" "$ITCH_STAGE/favicon.svg"
cp "$WEB_SRC/src/"*.js "$ITCH_STAGE/src/"
rm -f "$ITCH_STAGE/src/landing.js"
cp "$AUDIO_SRC/"*.wav "$ITCH_STAGE/audio/"

(cd "$ITCH_STAGE" && zip -qr "$ZIP_OUT" .)
rm -rf "$ITCH_STAGE"

if [ "$(uname -s)" = "Darwin" ] && [ -x "$ROOT_DIR/tools/generate_itch_cover.swift" ]; then
  swift "$ROOT_DIR/tools/generate_itch_cover.swift" "$COVER_OUT" "$BANNER_OUT"
fi

echo "Built GitHub Pages bundle: $OUT_DIR"
echo "Built itch.io ZIP:         $ZIP_OUT ($(du -h "$ZIP_OUT" | cut -f1))"
ls -lh "$OUT_DIR/audio/" | wc -l | awk '{print "Bundled WAV files:", $1 - 1}'
