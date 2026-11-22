#!/bin/bash
# Costruisce Hana.app a partire dal pacchetto SwiftPM.
#
#   Scripts/build_app.sh [debug|release]
#
# Produce build/Hana.app, firmato ad-hoc. La firma ad-hoc e' sufficiente per
# l'uso locale ed e' quella che serve perche' TCC registri i permessi di
# microfono e dettatura.

set -euo pipefail

CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="Hana"
BUNDLE_ID="com.hana.Hana"
BUILD_DIR="$ROOT/build"
APP="$BUILD_DIR/$APP_NAME.app"

VERSION="$(git describe --tags --abbrev=0 2>/dev/null || echo "1.0")"
VERSION="${VERSION#v}"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo "1")"

echo "==> Compilo ($CONFIG)"
swift build -c "$CONFIG"

BIN="$(swift build -c "$CONFIG" --show-bin-path)/$APP_NAME"
if [ ! -x "$BIN" ]; then
    echo "errore: binario non trovato in $BIN" >&2
    exit 1
fi

echo "==> Assemblo $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
printf 'APPL????' > "$APP/Contents/PkgInfo"

sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" \
    "$ROOT/Resources/Info.plist" > "$APP/Contents/Info.plist"

if [ ! -f "$ROOT/build/AppIcon.icns" ]; then
    echo "==> Genero l'icona"
    "$BIN" --make-icon "$ROOT/build/AppIcon.icns" > /dev/null
fi

if [ -f "$ROOT/build/AppIcon.icns" ]; then
    cp "$ROOT/build/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

plutil -lint "$APP/Contents/Info.plist" > /dev/null

echo "==> Firmo"
# Con un certificato locale l'identita' resta stabile e i permessi di sistema
# sopravvivono alle ricostruzioni. Senza, si ripiega sulla firma ad-hoc: funziona
# lo stesso, ma i permessi vanno riconcessi dopo ogni build.
IDENTITY="${HANA_SIGNING_IDENTITY:-Hana Development}"
if security find-identity -v -p codesigning 2>/dev/null | grep -qF "${IDENTITY}"; then
    echo "    con «${IDENTITY}»"
    codesign --force --sign "${IDENTITY}" --identifier "$BUNDLE_ID" "$APP"
else
    echo "    ad-hoc (i permessi andranno riconcessi dopo questa build)"
    echo "    per evitarlo una volta sola: Scripts/make_signing_cert.sh"
    codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
fi
codesign --verify --verbose=1 "$APP" 2>&1 | sed 's/^/    /'

echo "==> Fatto: $APP"
echo "    Avvia con: open \"$APP\""
