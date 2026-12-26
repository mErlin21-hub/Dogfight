#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
AUDIO_DIR="$ROOT_DIR/PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio"
MP4_OUT="$ROOT_DIR/dist/DogfightArena-Trailer-1080p60.mp4"
GIF_OUT="$ROOT_DIR/dist/DogfightArena-Cover-Animated.gif"
PREVIEW_DIR="${1:-}"

mkdir -p "$ROOT_DIR/dist"

echo "[1/2] Building DogfightTrailerRenderer (release)..."
swift build \
  --package-path "$ROOT_DIR/PhysicsPrototype" \
  --scratch-path /tmp/dogfight-build \
  -c release \
  --product DogfightTrailerRenderer

BIN="/tmp/dogfight-build/release/DogfightTrailerRenderer"
echo "[2/2] Rendering 1080p60 trailer MP4 & animated itch.io GIF cover..."
if [ -n "$PREVIEW_DIR" ]; then
  "$BIN" --audio-dir "$AUDIO_DIR" --mp4-out "$MP4_OUT" --gif-out "$GIF_OUT" --preview-dir "$PREVIEW_DIR"
else
  "$BIN" --audio-dir "$AUDIO_DIR" --mp4-out "$MP4_OUT" --gif-out "$GIF_OUT"
fi

ls -lh "$MP4_OUT" "$GIF_OUT"
