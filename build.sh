#!/bin/zsh
# Baut HearMeJam.app mit dem Swift-Paketmanager aus Xcode.
# Aufruf: ./build.sh            → nur bauen
#         ./build.sh install    → bauen und nach /Applications kopieren
set -euo pipefail
cd "$(dirname "$0")"

APP=build/HearMeJam.app

# Laufende Instanz beenden, sonst holt "open" nur das alte Fenster nach vorne
pkill -x HearMeJam 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

# Gebaut wird mit dem Swift-Paketmanager aus Xcode (Package.swift; bringt u. a. WhisperKit und
# die Makros für Apple Intelligence mit). Die Command Line Tools allein reichen dafür nicht.
if [[ ! -d /Applications/Xcode.app ]]; then
    echo "Xcode fehlt: bitte aus dem App Store installieren." >&2
    exit 1
fi
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

swift build -c release --product HearMeJam
BIN=$(swift build -c release --show-bin-path)
cp "$BIN/HearMeJam" "$APP/Contents/MacOS/HearMeJam"
mkdir -p "$APP/Contents/Resources"
# Ressourcen der Pakete (z. B. von WhisperKit) mitnehmen
for bundle in "$BIN"/*.bundle(N); do cp -R "$bundle" "$APP/Contents/Resources/"; done
cp Resources/Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# Tonerkennung für den VIDEO-Bereich: Basic Pitch von Spotify (Apache-Lizenz) für macOS übersetzen
xcrun coremlcompiler compile Resources/BasicPitch.mlpackage "$APP/Contents/Resources/" >/dev/null
cp Resources/BasicPitch-LICENSE.txt "$APP/Contents/Resources/"
# yt-dlp für YouTube-Links (setup-youtube.sh legt es in Tools/yt-dlp). -p behält die Zeitstempel,
# damit Python die mitgelieferten .pyc-Dateien nutzt statt alles neu zu übersetzen.
[[ -d Tools/yt-dlp ]] && cp -Rp Tools/yt-dlp "$APP/Contents/Resources/"
# Gitarren-Trennung (Demucs, setup-guitar.sh): bleibt wegen der Größe in Tools/demucs, die App bekommt
# nur das Skript und den Pfad zum Ordner Tools
cp Resources/separate_guitar.py "$APP/Contents/Resources/"
echo "$PWD/Tools" > "$APP/Contents/Resources/tools-path.txt"
# Genius-Token für die Songsuche (Datei steht in .gitignore, landet also nicht im Repository)
[[ -f genius-token.txt ]] && cp genius-token.txt "$APP/Contents/Resources/"

# Signieren: mit dem lokalen Zertifikat aus setup-signing.sh bleibt die Signatur über
# alle Builds gleich, und macOS merkt sich die Freigaben für Mikrofon und Spracherkennung.
# Ohne Zertifikat: Ad-hoc-Signatur (dann fragt macOS nach jedem Build erneut).
KEYCHAIN="$HOME/Library/Keychains/hearmejam-signing.keychain-db"
if [[ -f $KEYCHAIN ]]; then
    security unlock-keychain -p hearmejam "$KEYCHAIN"
    # Programmteile von yt-dlp (.so) einzeln mitsignieren
    find "$APP/Contents/Resources" -name "*.so" -exec codesign --force --sign "HearMeJam Local Signing" --keychain "$KEYCHAIN" {} \; 2>/dev/null || true
    codesign --force --sign "HearMeJam Local Signing" --keychain "$KEYCHAIN" "$APP"
else
    echo "Hinweis: ./setup-signing.sh einmal ausführen, sonst fragt macOS nach jedem Build erneut nach Berechtigungen."
    find "$APP/Contents/Resources" -name "*.so" -exec codesign --force --sign - {} \; 2>/dev/null || true
    codesign --force --sign - "$APP"
fi

# Die Entwicklungsversion nicht bei macOS registrieren, sonst taucht HearMeJam doppelt im Launchpad auf
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -u "$PWD/$APP" 2>/dev/null || true

echo "Fertig: $APP  →  starten mit: open $APP"

# ./build.sh install → zusätzlich nach /Applications kopieren (erscheint dann im Launchpad)
if [[ "${1:-}" == "install" ]]; then
    rm -rf /Applications/HearMeJam.app
    cp -R "$APP" /Applications/
    touch /Applications/HearMeJam.app   # Finder/Dock zeigen das neue Icon sofort
    echo "Installiert: /Applications/HearMeJam.app"
fi
