.PHONY: all build test app run logs icon lint format clean reset-perms cert install uninstall

CONFIG ?= release
APP    := build/Hana.app
PREFIX ?= /Applications
TARGET := $(PREFIX)/Hana.app

all: app

## Compila in debug (veloce, per lo sviluppo)
build:
	swift build

## Compila in release e assembla Hana.app
app:
	@Scripts/build_app.sh $(CONFIG)

## Esegue i test
test:
	swift test

## Ricostruisce e avvia l'app
run:
	@Scripts/run.sh

## Avvia e segue i log
logs:
	@Scripts/run.sh --logs

## Rigenera l'icona dell'app
icon:
	@swift build
	@.build/debug/Hana --make-icon build/AppIcon.icns

## Azzera i permessi microfono/dettatura (utile dopo una ricostruzione)
reset-perms:
	@Scripts/reset_permissions.sh

## Crea un certificato di firma locale (da lanciare una volta sola, chiede la password)
cert:
	@Scripts/make_signing_cert.sh

## Installa Hana in /Applications e la avvia (posizione stabile, avvio al login affidabile)
install: app
	@echo "==> Installo in $(TARGET)"
	@rm -rf "$(TARGET)"
	@cp -R "$(APP)" "$(TARGET)"
	@echo "==> Fatto. Hana è in $(PREFIX)."
	@echo "    Avviala da Spotlight (⌘Spazio, «Hana») o da Launchpad."
	@echo "    Per averla all'accesso: Interruttore in Impostazioni > Generale."
	@open "$(TARGET)"

## Rimuove Hana da /Applications
uninstall:
	@echo "==> Rimuovo $(TARGET)"
	@rm -rf "$(TARGET)"
	@echo "    Fatto. I dati in ~/Library/Application Support/Hana restano."

## Formatta e lint (se gli strumenti sono installati)
lint:
	@command -v swiftformat >/dev/null && swiftformat Sources Tests || echo "swiftformat non installato, salto"
	@command -v swiftlint  >/dev/null && swiftlint --quiet || echo "swiftlint non installato, salto"

format:
	@command -v swiftformat >/dev/null && swiftformat Sources Tests || echo "swiftformat non installato, salto"

clean:
	rm -rf .build build
