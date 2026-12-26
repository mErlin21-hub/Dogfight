#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WEB_SRC="$ROOT_DIR/web"
AUDIO_SRC="$ROOT_DIR/PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio"
OUT_DIR="$ROOT_DIR/dist/web"
ZIP_OUT="$ROOT_DIR/dist/DogfightArena-Web-itch.zip"
COVER_OUT="$ROOT_DIR/dist/itch-cover-630x500.png"

rm -rf "$OUT_DIR" "$ZIP_OUT"
mkdir -p "$OUT_DIR/audio"

cp -R "$WEB_SRC/"* "$OUT_DIR/"
cp "$AUDIO_SRC/"*.wav "$OUT_DIR/audio/"

(cd "$OUT_DIR" && zip -qr "$ZIP_OUT" .)

if [ "$(uname -s)" = "Darwin" ] && [ -x "$ROOT_DIR/tools/generate_itch_cover.swift" ]; then
  swift "$ROOT_DIR/tools/generate_itch_cover.swift" "$COVER_OUT"
fi

echo "Built Web bundle:  $OUT_DIR"
echo "Built itch.io ZIP: $ZIP_OUT ($(du -h "$ZIP_OUT" | cut -f1))"
ls -lh "$OUT_DIR/audio/" | wc -l | awk '{print "Bundled WAV files:", $1 - 1}'
