#!/bin/sh
# Writes a version and the checksum of a release zip into the Homebrew cask.
# Usage: tool/update_cask.sh <version> <zip> [cask file]
set -eu
if [ $# -lt 2 ]; then
  echo "Usage: $0 <version> <zip> [cask file]" >&2
  exit 1
fi
version=$1
zip=$2
cask=${3:-"$(dirname "$0")/../packaging/homebrew/tokenfootprint.rb"}
sha=$(shasum -a 256 "$zip" | cut -d ' ' -f 1)
sed -i.bak \
  -e "s/^  version \".*\"/  version \"$version\"/" \
  -e "s/^  sha256 \".*\"/  sha256 \"$sha\"/" \
  "$cask"
rm -f "$cask.bak"
echo "Cask set to $version ($sha)"
