#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p .build
staging=$(mktemp -d "$PWD/.build/signet-package.XXXXXXXX")
trap 'rm -rf "$staging"' EXIT
volume="$staging/volume"
app="$volume/Signet.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS"

for architecture in arm64 x86_64; do
    swift build --configuration release --arch "$architecture"
    binaries=$(swift build --configuration release --arch "$architecture" --show-bin-path)
    cp "$binaries/Signet" "$staging/Signet-$architecture"
done
lipo -create "$staging/Signet-arm64" "$staging/Signet-x86_64" -output "$contents/MacOS/Signet"
cp Scripts/Info.plist "$contents/Info.plist"
ditto Resources "$contents/Resources"
cp LICENSE "$contents/Resources/"
swift Scripts/MakeIcon.swift "$staging/Signet.iconset"
iconutil -c icns "$staging/Signet.iconset" -o "$contents/Resources/Signet.icns"
codesign --force --options runtime --sign - "$app"
codesign --verify --strict "$app"
ln -s /Applications "$volume/Applications"
hdiutil create -quiet -volname Signet -srcfolder "$volume" -format UDZO "$staging/Signet.dmg"
hdiutil verify "$staging/Signet.dmg"
mkdir -p dist
rm -rf dist/Signet.app
ditto "$app" dist/Signet.app
mv -f "$staging/Signet.dmg" dist/Signet.dmg
printf '%s\n' "$PWD/dist/Signet.dmg"
