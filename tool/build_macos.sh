#!/bin/sh
# Builds the release app and zips it for sharing: dist/TokenFootprint-macos.zip
set -eu
cd "$(dirname "$0")/.."
flutter build macos --release
mkdir -p dist
rm -f dist/TokenFootprint-macos.zip
ditto -c -k --keepParent build/macos/Build/Products/Release/TokenFootprint.app dist/TokenFootprint-macos.zip
echo "Created dist/TokenFootprint-macos.zip"
