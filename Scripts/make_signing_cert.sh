#!/bin/bash
# Crea un certificato di firma locale per Hana.
#
# PERCHE' SERVE
# Con la firma ad-hoc, ogni ricostruzione cambia l'impronta del binario: macOS
# considera l'app "diversa" e i permessi di microfono e dettatura gia' concessi
# non valgono piu'. Firmando con un certificato, l'identita' resta la stessa e i
# permessi sopravvivono alle ricostruzioni.
#
# Il certificato e' self-signed e vive solo nel portachiavi di questo Mac: non
# serve a distribuire l'app ad altri, serve a non dover riconcedere i permessi
# ogni volta.
#
# ATTENZIONE: questo script va lanciato da te, non da uno strumento automatico.
# L'ultimo passo fa comparire la richiesta della password del portachiavi, e
# macOS non permette di aggirarla.
#
#     Scripts/make_signing_cert.sh [nome]

set -euo pipefail

NAME="${1:-Hana Development}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if security find-identity -v -p codesigning 2>/dev/null | grep -qF "$NAME"; then
    echo "==> Il certificato «$NAME» esiste gia' ed e' utilizzabile."
    security find-identity -v -p codesigning | grep -F "$NAME" | sed 's/^/    /'
    exit 0
fi

echo "==> Genero la chiave e il certificato"
openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" \
    -subj "/CN=$NAME/O=Hana/C=IT" \
    -addext "basicConstraints=critical,CA:false" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    2>/dev/null

openssl pkcs12 -export -legacy \
    -out "$WORK/bundle.p12" \
    -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -passout pass:hana 2>/dev/null \
|| openssl pkcs12 -export \
    -out "$WORK/bundle.p12" \
    -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -passout pass:hana 2>/dev/null

echo "==> Lo importo nel portachiavi di login"
# `-T /usr/bin/codesign` preautorizza codesign a usare la chiave: senza, macOS
# chiederebbe il permesso a ogni firma.
security import "$WORK/bundle.p12" \
    -k "$KEYCHAIN" \
    -P hana \
    -T /usr/bin/codesign \
    -T /usr/bin/security > /dev/null

# Senza questo passaggio la chiave resta invisibile a codesign.
security set-key-partition-list \
    -S apple-tool:,apple:,codesign: \
    -s -k "" "$KEYCHAIN" > /dev/null 2>&1 || true

echo
echo "==> Ultimo passo: la fiducia per la firma del codice."
echo "    Sta per comparire la richiesta della password del portachiavi."
echo "    Serve: senza fiducia esplicita, codesign non vede il certificato."
echo
security add-trusted-cert -r trustRoot -p codeSign -k "$KEYCHAIN" "$WORK/cert.pem"

echo
echo "==> Fatto. Identita' disponibili:"
security find-identity -v -p codesigning | sed 's/^/    /'

echo
echo "Da adesso «make app» firma con questo certificato invece che ad-hoc,"
echo "e i permessi gia' concessi restano validi fra una build e l'altra."
echo
echo "Nota: la fiducia vale solo per questo Mac e solo per te. Per toglierla:"
echo "    security delete-certificate -c \"$NAME\" \"$KEYCHAIN\""
