#!/bin/zsh
# Richtet YouTube-Links für den VIDEO-Bereich ein: lädt yt-dlp (Open Source) in diesen Projektordner,
# nach Tools/yt-dlp. Nichts wird global installiert, es bleibt kein pip-Cache zurück.
# Danach: ./build.sh install (packt yt-dlp mit in die App).
#
# Aktualisieren (YouTube ändert öfter etwas): dieses Skript einfach noch einmal ausführen.
set -euo pipefail
cd "$(dirname "$0")"

# Das echte Python (nicht der Platzhalter der Command Line Tools)
PYTHON=$(python3 -c 'import sys; print(sys.executable)')
echo "Python: $PYTHON"

rm -rf Tools/yt-dlp
"$PYTHON" -m pip install --no-cache-dir --disable-pip-version-check --quiet \
    --target Tools/yt-dlp "yt-dlp[default]"
# Die App startet yt-dlp mit genau diesem Python (die Zusatzpakete passen nur zu ihm)
echo "$PYTHON" > Tools/yt-dlp/python-path.txt

VERSION=$("$PYTHON" -I -c 'import sys; sys.path.insert(0, "Tools/yt-dlp"); from yt_dlp.version import __version__; print(__version__)')
echo "Fertig: yt-dlp $VERSION in Tools/yt-dlp  →  jetzt ./build.sh install"
