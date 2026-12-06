#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD_DIR="$PWD/artifacts/macos-build"
APP_DIR="$PWD/artifacts/LongSnapLite.app"
IDENTITY="Local Development Code Signing"
BUNDLE_ID="com.alexbeats.longsnaplite"
mkdir -p "$BUILD_DIR" "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
ARCHS="${LONGSNAP_ARCHS:-arm64 x86_64}"
for ARCH in $ARCHS; do
  xcrun clang -std=c11 -O3 -Wall -Wextra -Werror -arch "$ARCH" -mmacosx-version-min=14.0 -c native/longsnap-core.c -o "$BUILD_DIR/core-$ARCH.o"
  xcrun swiftc -swift-version 5 -O -target "$ARCH-apple-macos14.0" -import-objc-header native/longsnap-core.h macos/Sources/*.swift "$BUILD_DIR/core-$ARCH.o" -o "$BUILD_DIR/LongSnapLite-$ARCH"
done
if [ "$ARCHS" = "arm64" ]; then
  cp "$BUILD_DIR/LongSnapLite-arm64" "$APP_DIR/Contents/MacOS/LongSnapLite"
else
  xcrun lipo -create "$BUILD_DIR/LongSnapLite-arm64" "$BUILD_DIR/LongSnapLite-x86_64" -output "$APP_DIR/Contents/MacOS/LongSnapLite"
fi
cp assets/app-icon.icns "$APP_DIR/Contents/Resources/app-icon.icns"
cp macos/Info.plist "$APP_DIR/Contents/Info.plist"
codesign --force --timestamp=none --identifier "$BUNDLE_ID" --sign "$IDENTITY" "$APP_DIR"
REQUIREMENT="$(codesign -d -r- "$APP_DIR" 2>&1)"
printf '%s\n' "$REQUIREMENT"
if [[ "$REQUIREMENT" != *"certificate leaf"* ]]; then
  printf '%s\n' 'The app must be signed with the fixed local certificate.' >&2
  exit 1
fi
printf '%s\n' "$APP_DIR"
