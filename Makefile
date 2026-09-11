PREFIX ?= $(HOME)/.local
BIN    := build/jiggle
SRC    := src/jiggle.swift

.PHONY: all install uninstall clean

all: $(BIN)

$(BIN): $(SRC)
	@mkdir -p build
	swiftc -O -o $(BIN) $(SRC)

install: $(BIN)
	@mkdir -p $(PREFIX)/bin
	install -m 0755 $(BIN) $(PREFIX)/bin/jiggle
	@echo "installed to $(PREFIX)/bin/jiggle"

uninstall:
	rm -f $(PREFIX)/bin/jiggle

clean:
	rm -rf build
