#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PACKAGE_DIR="$ROOT_DIR/PhysicsPrototype"
DIST_DIR="$ROOT_DIR/dist"
INSTALL_DIR="${DOGFIGHT_APP_DIR:-$HOME/Applications}"
APP_NAME="Dogfight Arena"
RESOURCE_BUNDLE_NAME="DogfightPhysicsPrototype_DogfightMacShell.bundle"
VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
APP_PATH="$INSTALL_DIR/$APP_NAME $VERSION.app"
ZIP_PATH="$DIST_DIR/$APP_NAME $VERSION.zip"

if [[ -e "$APP_PATH" || -e "$ZIP_PATH" ]]; then
    print -u2 "Refusing to replace an existing $VERSION app in $INSTALL_DIR or ZIP in $DIST_DIR"
    print -u2 "Move or remove the older artifact explicitly, then run this builder again."
    exit 2
fi

mkdir -p "$DIST_DIR" "$INSTALL_DIR"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dogfight-app.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
STAGED_APP="$STAGING_DIR/$APP_NAME.app"
STAGED_ZIP="$STAGING_DIR/$APP_NAME.zip"
SWIFT_SCRATCH_DIR="$STAGING_DIR/swift-build"

pushd "$PACKAGE_DIR" >/dev/null
swift build -c release --product DogfightMacShell --scratch-path "$SWIFT_SCRATCH_DIR"
BIN_DIR="$(swift build -c release --show-bin-path --scratch-path "$SWIFT_SCRATCH_DIR")"
popd >/dev/null

mkdir -p "$STAGED_APP/Contents/MacOS" "$STAGED_APP/Contents/Resources"
ditto "$BIN_DIR/DogfightMacShell" "$STAGED_APP/Contents/MacOS/DogfightMacShell"
ditto "$BIN_DIR/$RESOURCE_BUNDLE_NAME" "$STAGED_APP/Contents/Resources/$RESOURCE_BUNDLE_NAME"
chmod 755 "$STAGED_APP/Contents/MacOS/DogfightMacShell"

INFO_PLIST="$STAGED_APP/Contents/Info.plist"
plutil -create xml1 "$INFO_PLIST"
plutil -insert CFBundleDisplayName -string "$APP_NAME" "$INFO_PLIST"
plutil -insert CFBundleExecutable -string DogfightMacShell "$INFO_PLIST"
plutil -insert CFBundleIdentifier -string com.cleanroom.dogfightarena.prototype "$INFO_PLIST"
plutil -insert CFBundleName -string "$APP_NAME" "$INFO_PLIST"
plutil -insert CFBundlePackageType -string APPL "$INFO_PLIST"
plutil -insert CFBundleShortVersionString -string "$VERSION" "$INFO_PLIST"
plutil -insert CFBundleVersion -string "$VERSION" "$INFO_PLIST"
plutil -insert LSApplicationCategoryType -string public.app-category.action-games "$INFO_PLIST"
plutil -insert LSMinimumSystemVersion -string 15.0 "$INFO_PLIST"
plutil -insert NSHighResolutionCapable -bool true "$INFO_PLIST"
plutil -insert GCSupportsControllerUserInteraction -bool true "$INFO_PLIST"
plutil -insert GCSupportedGameControllers -xml '<array><dict><key>ProfileName</key><string>ExtendedGamepad</string></dict><dict><key>ProfileName</key><string>MicroGamepad</string></dict></array>' "$INFO_PLIST"

xattr -cr "$STAGED_APP"
codesign --force --sign - "$STAGED_APP"
xattr -cr "$STAGED_APP"
codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
COPYFILE_DISABLE=1 ditto -c -k --keepParent "$STAGED_APP" "$STAGED_ZIP"
unzip -t "$STAGED_ZIP" >/dev/null
mv "$STAGED_APP" "$APP_PATH"
mv "$STAGED_ZIP" "$ZIP_PATH"
xattr -cr "$APP_PATH"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
unzip -t "$ZIP_PATH" >/dev/null

print "$APP_PATH"
print "$ZIP_PATH"