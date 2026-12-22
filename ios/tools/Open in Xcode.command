#!/bin/bash
# Double-click this file in Finder to (re)build the Xcode project and open it.
# Run it again after each pull, so new files show up in Xcode.
set -e
cd "$(dirname "$0")/.."          # the ios folder

# 1. XcodeGen turns project.yml into Gaston.xcodeproj. Downloaded once, kept in tools/.bin.
XCODEGEN="$(command -v xcodegen || true)"
if [ -z "$XCODEGEN" ]; then
  XCODEGEN="tools/.bin/xcodegen/bin/xcodegen"
  if [ ! -x "$XCODEGEN" ]; then
    echo "Downloading XcodeGen (once)…"
    mkdir -p tools/.bin
    curl -fsSL -o tools/.bin/xcodegen.zip https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
    unzip -q -o tools/.bin/xcodegen.zip -d tools/.bin
    rm tools/.bin/xcodegen.zip
  fi
fi

# 2. Your Apple Team ID, asked for once and kept on this Mac only.
if [ ! -s tools/.team-id ]; then
  echo
  echo "Paste your Apple Team ID (10 letters and numbers, from developer.apple.com/account > Membership details), then press Return:"
  read -r TEAM
  echo "$TEAM" | tr -d '[:space:]' > tools/.team-id
fi
export GASTON_TEAM_ID="$(cat tools/.team-id)"

# 3. The French dictionary (built on GitHub, about 25 MB): fetched once, then only when a newer one exists.
DICT=Gaston/Resources/gaston-dict.sqlite
echo "Checking the dictionary…"
if [ -s "$DICT" ]; then
  curl -fsSL -z "$DICT" -o "$DICT.new" https://github.com/mia962003/gaston/releases/download/dictionary/gaston-dict.sqlite && [ -s "$DICT.new" ] && mv "$DICT.new" "$DICT" || rm -f "$DICT.new"
else
  curl -fL --progress-bar -o "$DICT" https://github.com/mia962003/gaston/releases/download/dictionary/gaston-dict.sqlite
fi

# 4. Build the project and open it.
"$XCODEGEN" generate --quiet
open Gaston.xcodeproj
echo "Done. You can close this window."
