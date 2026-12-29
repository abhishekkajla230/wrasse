#!/bin/bash
# Builds dist/Wrasse.app. Needs only Apple's command line tools.
set -euo pipefail
cd "$(dirname "$0")"
work="$HOME/Library/Caches/wrasse-build"   # outside Documents, so iCloud never touches build files
version="$(cat VERSION)"

# One app for both Apple silicon and Intel Macs.
for cpu in arm64 x86_64; do swift build -c release --triple "$cpu-apple-macosx14.0" --scratch-path "$work/$cpu" --product Wrasse; done
bin="$work/Wrasse"
lipo -create "$work/arm64/release/Wrasse" "$work/x86_64/release/Wrasse" -output "$bin"
./offline-check.sh "$bin"
app="$work/Wrasse.app"
rm -rf "$app" "$work/art"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/art/Wrasse.iconset"
cp "$bin" "$app/Contents/MacOS/Wrasse"

"$bin" --pictures "$work/art"
for s in 16 32 128 256 512; do
  sips -z $s $s "$work/art/icon.png" --out "$work/art/Wrasse.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$work/art/icon.png" --out "$work/art/Wrasse.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$work/art/Wrasse.iconset" -o "$app/Contents/Resources/Wrasse.icns"

cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Wrasse</string>
<key>CFBundleExecutable</key><string>Wrasse</string>
<key>CFBundleIdentifier</key><string>io.github.abhishekkajla230.wrasse</string>
<key>CFBundleIconFile</key><string>Wrasse</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSDownloadsFolderUsageDescription</key><string>Wrasse looks here for old installers and big files you may have forgotten.</string>
</dict></plist>
P
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p dist && rm -rf dist/Wrasse.app && ditto --noextattr "$app" dist/Wrasse.app

# The download: a disk image with the usual "drag to Applications" layout.
rm -rf "$work/dmg" dist/Wrasse.dmg && mkdir "$work/dmg"
ditto --noextattr "$app" "$work/dmg/Wrasse.app" && ln -s /Applications "$work/dmg/Applications"
hdiutil create -quiet -volname Wrasse -srcfolder "$work/dmg" -format UDZO dist/Wrasse.dmg
echo "Built dist/Wrasse.app and dist/Wrasse.dmg"
