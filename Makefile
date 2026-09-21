PREFIX ?= $(HOME)/.local
BIN    := build/jiggle
SRC    := src/jiggle.swift
LABEL  := com.fmagta.jiggle
PLIST  := $(HOME)/Library/LaunchAgents/$(LABEL).plist
LOG    := $(HOME)/Library/Logs/jiggle.log

.PHONY: all install uninstall install-agent uninstall-agent clean

all: $(BIN)

$(BIN): $(SRC)
	@mkdir -p build
	swiftc -O -o $(BIN) $(SRC)

install: $(BIN)
	@mkdir -p $(PREFIX)/bin
	install -m 0755 $(BIN) $(PREFIX)/bin/jiggle
	@echo "installed to $(PREFIX)/bin/jiggle"

# Reinstalling is also how you apply edited flags, so bootout first and ignore
# the error when nothing is loaded yet.
install-agent: install
	@mkdir -p $(HOME)/Library/LaunchAgents $(HOME)/Library/Logs
	sed -e 's|__BIN__|$(PREFIX)/bin/jiggle|' -e 's|__LOG__|$(LOG)|' \
		launchd/$(LABEL).plist > $(PLIST)
	@launchctl bootout gui/$(shell id -u)/$(LABEL) 2>/dev/null || true
	launchctl bootstrap gui/$(shell id -u) $(PLIST)
	@echo "agent loaded; logging to $(LOG)"

uninstall-agent:
	@launchctl bootout gui/$(shell id -u)/$(LABEL) 2>/dev/null || true
	rm -f $(PLIST)
	@echo "agent removed"

uninstall:
	rm -f $(PREFIX)/bin/jiggle

clean:
	rm -rf build
