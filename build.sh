#!/bin/bash
# Build Moyo.saver into dist/ and sign it ad-hoc.
set -euo pipefail

cd "$(dirname "$0")"

PROJECT="Moyo.xcodeproj"
TARGET="Moyo"
# The ScreenSaverView subclass's @objc name; NSPrincipalClass must match it.
PRINCIPAL="MoyoView"
CONFIG="Release"
DERIVED="build"
PRODUCT="$DERIVED/Build/Products/$CONFIG/$TARGET.saver"

echo "==> Building $TARGET ($CONFIG)"
xcodebuild \
    -project "$PROJECT" \
    -scheme "$TARGET" \
    -configuration "$CONFIG" \
    -derivedDataPath "$DERIVED" \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGNING_REQUIRED=YES \
    CODE_SIGNING_ALLOWED=YES \
    clean build

[ -d "$PRODUCT" ] || { echo "error: $PRODUCT not produced"; exit 1; }

echo "==> Staging dist/$TARGET.saver"
rm -rf "dist/$TARGET.saver"
mkdir -p dist
cp -R "$PRODUCT" "dist/$TARGET.saver"

# Quarantine on a screensaver bundle makes macOS refuse to load it.
xattr -cr "dist/$TARGET.saver"

echo "==> Re-signing ad-hoc"
codesign --force --deep --sign - "dist/$TARGET.saver"
codesign --verify --deep --strict "dist/$TARGET.saver"

# The metallib must ship inside the bundle; Renderer loads it from Bundle(for:).
[ -f "dist/$TARGET.saver/Contents/Resources/default.metallib" ] \
    || { echo "error: default.metallib missing from bundle"; exit 1; }

# NSPrincipalClass must be the bare @objc name, not Module.Class.
FOUND=$(/usr/libexec/PlistBuddy -c "Print :NSPrincipalClass" "dist/$TARGET.saver/Contents/Info.plist")
[ "$FOUND" = "$PRINCIPAL" ] \
    || { echo "error: NSPrincipalClass is '$FOUND', expected '$PRINCIPAL'"; exit 1; }

echo
echo "Built dist/$TARGET.saver"
echo "Install with:"
echo "  cp -R dist/$TARGET.saver ~/Library/Screen\\ Savers/"
