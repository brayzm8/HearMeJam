#!/bin/zsh
# Erzeugt Resources/AppIcon.icns aus Tools/AppIcon.swift.
# Nur nötig, wenn das Icon geändert werden soll – build.sh nutzt die fertige .icns.
set -euo pipefail
cd "$(dirname "$0")"

SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
[[ -d $SDK ]] || SDK=$(xcrun --show-sdk-path --sdk macosx)

TMP=$(mktemp -d)
swiftc -parse-as-library -sdk "$SDK" -target "$(uname -m)-apple-macos13.0" \
    Tools/AppIcon.swift -o "$TMP/render-icon"
"$TMP/render-icon" "$TMP/icon_1024.png"

# Alle Größen, die macOS erwartet
SET="$TMP/AppIcon.iconset"
mkdir -p "$SET"
for size in 16 32 128 256 512; do
    sips -z $size $size "$TMP/icon_1024.png" --out "$SET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$TMP/icon_1024.png" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
cp "$TMP/icon_1024.png" Resources/AppIcon.png
rm -rf "$TMP"
echo "Fertig: Resources/AppIcon.icns"
