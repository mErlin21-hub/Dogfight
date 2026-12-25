#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TV_DIR="$ROOT_DIR/AndroidTV"
AUDIO_SRC="$ROOT_DIR/PhysicsPrototype/Sources/DogfightMacShell/Resources/Audio"
DIST_DIR="$ROOT_DIR/dist"
OUT_APK="$DIST_DIR/DogfightArena-TV.apk"

export JAVA_HOME="${JAVA_HOME:-/Users/rvandlik/Library/Android/jdk21/Contents/Home}"
export PATH="$JAVA_HOME/bin:$PATH"
ANDROID_SDK="${ANDROID_SDK:-/Users/rvandlik/Library/Android/sdk}"
BUILD_TOOLS="$ANDROID_SDK/build-tools/35.0.0"
PLATFORM_JAR="$ANDROID_SDK/platforms/android-35/android.jar"
ADB="$ANDROID_SDK/platform-tools/adb"
KEYSTORE="${HOME}/.android/debug.keystore"

DEPLOY_TARGET=""
if [[ "${1:-}" == "--deploy" && -n "${2:-}" ]]; then
    DEPLOY_TARGET="$2"
fi

# Generate TV banner & icon directly into AndroidTV/res if missing or always refresh cleanly.
swift "$ROOT_DIR/tools/generate_tv_graphics.swift" \
    "$TV_DIR/res/drawable-xhdpi/tv_banner.png" \
    "$TV_DIR/res/mipmap-xxhdpi/ic_launcher.png"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/dogfight-tv.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$STAGE/res" "$STAGE/compiled" "$STAGE/gen" "$STAGE/classes" "$STAGE/dex" "$DIST_DIR"
cp -R "$TV_DIR/res/." "$STAGE/res/"
mkdir -p "$STAGE/res/raw"
cp "$AUDIO_SRC"/dfx_*.wav "$STAGE/res/raw/"

echo "[1/5] Compiling Android resources..."
"$BUILD_TOOLS/aapt2" compile --dir "$STAGE/res" -o "$STAGE/compiled/resources.zip"

echo "[2/5] Linking APK resources & generating R.java..."
"$BUILD_TOOLS/aapt2" link \
    -I "$PLATFORM_JAR" \
    --manifest "$TV_DIR/AndroidManifest.xml" \
    --java "$STAGE/gen" \
    -o "$STAGE/unsigned.apk" \
    "$STAGE/compiled/resources.zip" \
    --auto-add-overlay

echo "[3/5] Compiling Java sources..."
JAVA_FILES=("$STAGE/gen"/com/cleanroom/dogfighttv/R.java "$TV_DIR"/src/com/cleanroom/dogfighttv/*.java)
"$JAVA_HOME/bin/javac" \
    --release 11 \
    -classpath "$PLATFORM_JAR" \
    -d "$STAGE/classes" \
    "${JAVA_FILES[@]}"

echo "[4/5] Converting bytecode to DEX..."
CLASS_FILES=($(find "$STAGE/classes" -name "*.class"))
"$BUILD_TOOLS/d8" \
    --lib "$PLATFORM_JAR" \
    --min-api 26 \
    --output "$STAGE/dex" \
    "${CLASS_FILES[@]}"

(
    cd "$STAGE/dex"
    zip -qj "$STAGE/unsigned.apk" classes.dex
)

echo "[5/5] Aligning & signing APK..."
"$BUILD_TOOLS/zipalign" -f -p 4 "$STAGE/unsigned.apk" "$STAGE/aligned.apk"
"$BUILD_TOOLS/apksigner" sign \
    --ks "$KEYSTORE" \
    --ks-key-alias androiddebugkey \
    --ks-pass pass:android \
    --key-pass pass:android \
    --out "$OUT_APK" \
    "$STAGE/aligned.apk"
"$BUILD_TOOLS/apksigner" verify "$OUT_APK"
echo "Built & verified: $OUT_APK"

if [[ -n "$DEPLOY_TARGET" ]]; then
    echo "Installing onto $DEPLOY_TARGET..."
    "$ADB" -s "$DEPLOY_TARGET" install -r "$OUT_APK"
    echo "Launching on $DEPLOY_TARGET..."
    "$ADB" -s "$DEPLOY_TARGET" shell am start -n com.cleanroom.dogfighttv/.MainActivity
fi
