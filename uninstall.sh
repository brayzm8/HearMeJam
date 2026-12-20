#!/bin/zsh
# Entfernt alles, was HearMeJam außerhalb dieses Projektordners angelegt hat:
# die App in /Applications, ihre Daten (Whisper-Modell, Videos, Aufnahmen), Einstellungen, Cache,
# den Genius-Token im Schlüsselbund, das Signatur-Zertifikat und die Mikrofon-Freigabe.
# Danach kann der Projektordner selbst einfach in den Papierkorb (darin liegt auch yt-dlp).
set -uo pipefail

ID=de.patrick.HearMeJam
L="$HOME/Library"

echo "Das wird gelöscht:"
echo "  /Applications/HearMeJam.app"
echo "  $L/Application Support/HearMeJam   (u. a. das Whisper-Modell, ca. 1,5 GB)"
echo "  Einstellungen, Cache und Fensterzustand von $ID"
echo "  Genius-Token im Schlüsselbund, Signatur-Zertifikat, Mikrofon-Freigabe"
read -q "?Wirklich alles löschen? (j/n) " || { echo; echo "Abgebrochen."; exit 0; }
echo

pkill -x HearMeJam 2>/dev/null
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -u /Applications/HearMeJam.app 2>/dev/null
rm -rf /Applications/HearMeJam.app
rm -rf "$L/Application Support/HearMeJam"
rm -rf "$L/Caches/$ID" "$L/HTTPStorages/$ID" "$L/HTTPStorages/$ID.binarycookies" \
       "$L/Saved Application State/$ID.savedState" "$L/WebKit/$ID"
defaults delete "$ID" 2>/dev/null
rm -f "$L/Preferences/$ID.plist"
security delete-generic-password -s "$ID" >/dev/null 2>&1
security delete-keychain "$L/Keychains/hearmejam-signing.keychain-db" 2>/dev/null
tccutil reset Microphone "$ID" >/dev/null 2>&1

echo "Fertig. Jetzt kann der Ordner $(cd "$(dirname "$0")" && pwd) in den Papierkorb."
