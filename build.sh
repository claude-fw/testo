#!/bin/sh
# Costruisce Testo.app e la mette in ~/Applications.
set -e
cd "$(dirname "$0")"
APP=build/Testo.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" ~/Applications
swiftc -O -swift-version 5 main.swift -o "$APP/Contents/MacOS/Testo"
cp Info.plist "$APP/Contents/"
cp index.html "$APP/Contents/Resources/"
# Signing: SIGN_IDENTITY, or the name written in .sign-identity (git-ignored), otherwise ad-hoc.
# A stable identity keeps macOS permissions across rebuilds.
ID="${SIGN_IDENTITY:-$(head -n1 .sign-identity 2>/dev/null || true)}"
codesign --force --sign "${ID:--}" "$APP" 2>/dev/null || codesign --force --sign - "$APP"
[ -n "$NO_INSTALL" ] && { echo "Built: $APP"; exit 0; }
ditto "$APP" ~/Applications/Testo.app
echo "Pronta: ~/Applications/Testo.app"
