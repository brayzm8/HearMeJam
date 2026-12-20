#!/bin/zsh
# Richtet die Gitarren-Trennung für den VIDEO-Bereich ein: Demucs (Open Source von Meta) trennt eine
# Aufnahme in Gesang, Schlagzeug, Bass, Gitarre, Piano und Rest. Die App hört dann nur die Gitarre ab.
# Alles kommt nach Tools/demucs (PyTorch, Demucs und das Modell htdemucs_6s, zusammen gut 1 GB).
# Nichts wird global installiert, es bleibt kein Cache zurück.
#
# Danach: ./build.sh install
set -euo pipefail
cd "$(dirname "$0")"

# Das echte Python (nicht der Platzhalter der Command Line Tools)
PYTHON=$(python3 -c 'import sys; print(sys.executable)')
echo "Python: $PYTHON"

rm -rf Tools/demucs
mkdir -p Tools/demucs
echo "Lädt PyTorch und Demucs (gut 1 GB, dauert ein paar Minuten) …"
# PyTorch und die kleinen Helfer, die Demucs zum Trennen braucht …
"$PYTHON" -m pip install --no-cache-dir --disable-pip-version-check --quiet \
    --target Tools/demucs/packages torch numpy einops julius pyyaml tqdm certifi
# … und Demucs selbst ohne seine übrigen Abhängigkeiten: Die sind nur zum Einlesen von MP3s und zum
# Trainieren da (und lassen sich für neue Python-Versionen oft nicht installieren). Das Einlesen
# übernimmt separate_guitar.py selbst.
"$PYTHON" -m pip install --no-cache-dir --disable-pip-version-check --quiet --no-deps \
    --target Tools/demucs/packages demucs openunmix
# Die App startet Demucs mit genau diesem Python (die Pakete passen nur zu ihm)
echo "$PYTHON" > Tools/demucs/python-path.txt

echo "Lädt das Modell htdemucs_6s …"
# Das Python von python.org bringt keine Zertifikate fürs Internet mit – die aus certifi nehmen
CERTIFICATES=$("$PYTHON" -I -c 'import sys; sys.path.insert(0, "Tools/demucs/packages"); import certifi; print(certifi.where())')
SSL_CERT_FILE="$CERTIFICATES" TORCH_HOME="$PWD/Tools/demucs/models" "$PYTHON" -I -c '
import sys; sys.path.insert(0, "Tools/demucs/packages")
from demucs.pretrained import get_model
get_model("htdemucs_6s")'

echo "Fertig: $(du -sh Tools/demucs | cut -f1) in Tools/demucs  →  jetzt ./build.sh install"
