#!/bin/bash
# Azzera i permessi TCC di Hana.
#
# Serve perche' la firma ad-hoc cambia a ogni ricostruzione del binario: macOS
# puo' allora considerare l'app "diversa" e i permessi gia' concessi non valgono
# piu'. Azzerandoli si riottengono i prompt puliti al prossimo avvio.

set -euo pipefail

BUNDLE_ID="${1:-com.hana.Hana}"

echo "==> Azzero i permessi per $BUNDLE_ID"
for service in Microphone SpeechRecognition; do
    if tccutil reset "$service" "$BUNDLE_ID" 2>/dev/null; then
        echo "    $service: azzerato"
    else
        echo "    $service: niente da azzerare"
    fi
done

echo "==> Riavvia Hana per rivedere i prompt."
