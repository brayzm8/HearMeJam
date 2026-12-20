#!/bin/zsh
# Legt einmalig ein lokales Signatur-Zertifikat an. Damit bleibt die Signatur der App
# über alle Builds gleich und macOS fragt nicht nach jedem Build erneut nach
# Mikrofon und Spracherkennung. Das Zertifikat liegt in einem eigenen Schlüsselbund,
# der normale Anmelde-Schlüsselbund bleibt unberührt.
#
# Rückgängig machen: security delete-keychain ~/Library/Keychains/hearmejam-signing.keychain-db
set -euo pipefail

NAME="HearMeJam Local Signing"
KEYCHAIN="$HOME/Library/Keychains/hearmejam-signing.keychain-db"
PASS="hearmejam" # schützt nur dieses lokale Entwickler-Zertifikat

# codesign findet die Identität nur, wenn der Schlüsselbund in der Suchliste steht
add_to_search_list() {
    local current=(${(f)"$(security list-keychains -d user | tr -d '" ')"})
    if (( ! ${current[(Ie)$KEYCHAIN]} )); then
        security list-keychains -d user -s "${current[@]}" "$KEYCHAIN"
    fi
}

if [[ -f $KEYCHAIN ]]; then
    add_to_search_list
    echo "Schon eingerichtet: $KEYCHAIN"
    exit 0
fi

TMP=$(mktemp -d)
cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:FALSE
CNF

/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
    -out "$TMP/identity.p12" -passout "pass:$PASS"

security create-keychain -p "$PASS" "$KEYCHAIN"
security set-keychain-settings "$KEYCHAIN" # nicht automatisch sperren
security unlock-keychain -p "$PASS" "$KEYCHAIN"
security import "$TMP/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASS" "$KEYCHAIN" >/dev/null
add_to_search_list

rm -rf "$TMP"
echo "Fertig: Zertifikat „$NAME“ in $KEYCHAIN"
