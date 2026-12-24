#!/bin/sh
set -eu
cd "$(dirname "$0")"

case "${1-}" in
  "") install=false ;;
  --install) install=true ;;
  *) echo "usage: $0 [--install]" >&2; exit 2 ;;
esac

xcodebuild -project Analemma.xcodeproj -scheme Analemma -configuration Release \
  -derivedDataPath .build/xcode -allowProvisioningUpdates build
rm -rf dist/Analemma.app
mkdir -p dist
ditto .build/xcode/Build/Products/Release/Analemma.app dist/Analemma.app
echo "Built $(pwd)/dist/Analemma.app"

if $install; then
  pkill -x Analemma || true
  while pgrep -x Analemma >/dev/null; do sleep 0.2; done
  rm -rf /Applications/Analemma.app
  ditto dist/Analemma.app /Applications/Analemma.app
  settings="$HOME/Library/Application Support/Analemma/settings.json"
  if [ -f settings.local.json ] && [ ! -e "$settings" ]; then
    mkdir -p "$(dirname "$settings")"
    cp settings.local.json "$settings"
  fi
  open /Applications/Analemma.app
  echo "Installed /Applications/Analemma.app"
fi
