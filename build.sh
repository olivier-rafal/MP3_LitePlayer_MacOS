#!/bin/sh
# ./build.sh          construit "Lecteur MP3.app"
# ./build.sh install  construit puis copie dans /Applications
# ./build.sh test     vérifie la logique
set -e
cd "$(dirname "$0")"
mkdir -p .build

if [ "$1" = test ]; then
    swiftc -parse-as-library Sources/LecteurMP3/Logic.swift Sources/LecteurMP3/Player.swift \
        Sources/LecteurMP3/PlaylistStore.swift Tests/check.swift -o .build/check
    exec .build/check
fi

swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 Sources/LecteurMP3/*.swift -o .build/LecteurMP3
APP="Lecteur MP3.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/LecteurMP3 "$APP/Contents/MacOS/"

swift icon.swift .build/icon.png
mkdir -p .build/AppIcon.iconset
for s in 16 32 128 256 512; do
    sips -z $s $s .build/icon.png --out .build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) .build/icon.png --out .build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns .build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Lecteur MP3</string>
<key>CFBundleIdentifier</key><string>local.lecteurmp3</string>
<key>CFBundleExecutable</key><string>LecteurMP3</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>MP3 ou dossier</string>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>Alternate</string>
<key>LSItemContentTypes</key><array><string>public.mp3</string><string>public.folder</string></array>
</dict></array>
</dict></plist>
EOF
codesign --force -s - "$APP"

if [ "$1" = install ]; then
    rm -rf "/Applications/$APP"
    cp -R "$APP" /Applications/
fi
echo OK
