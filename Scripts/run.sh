#!/bin/bash
# Ricostruisce Hana.app, chiude l'istanza precedente e la riapre.
#
#   Scripts/run.sh            ricostruisce e avvia
#   Scripts/run.sh --logs     come sopra, e poi segue i log nel terminale
#   Scripts/run.sh --keep     avvia senza ricostruire

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FOLLOW_LOGS=0
REBUILD=1
for arg in "$@"; do
    case "$arg" in
        --logs) FOLLOW_LOGS=1 ;;
        --keep) REBUILD=0 ;;
        *) echo "opzione sconosciuta: $arg" >&2; exit 2 ;;
    esac
done

if [ "$REBUILD" = "1" ]; then
    "$ROOT/Scripts/build_app.sh" release
fi

echo "==> Chiudo l'istanza precedente"
pkill -x Hana 2>/dev/null || true
# Lascia a launchd il tempo di accorgersi della terminazione.
sleep 0.4

echo "==> Avvio"
open "$ROOT/build/Hana.app"

if [ "$FOLLOW_LOGS" = "1" ]; then
    echo "==> Log (Ctrl-C per uscire)"
    log stream --style compact --predicate 'subsystem BEGINSWITH "com.hana.Hana"'
fi
