# ObjASM-8 — 8-bit object-oriented scripting system for an Altair 8800 style machine
PYTHON  ?= python3
CC      ?= cc
CFLAGS  ?= -O2 -Wall -Wextra

# MySQL client library: auto-detected (MySQL or MariaDB). `make NOMYSQL=1` to build without.
ifndef NOMYSQL
MYSQL_CONFIG := $(shell command -v mysql_config 2>/dev/null || command -v mariadb_config 2>/dev/null)
endif
ifneq ($(MYSQL_CONFIG),)
DB_CFLAGS := -DWITH_MYSQL $(shell $(MYSQL_CONFIG) --cflags)
DB_LIBS   := $(shell $(MYSQL_CONFIG) --libs)
endif

BOARD_SRC := emu/cpu8080.c emu/bus.c emu/sio2.c emu/tape.c emu/panel.c emu/dbbridge.c \
             emu/terminal.c emu/vdp.c emu/apu.c
EMU_SRC   := emu/main.c $(BOARD_SRC)
CONSOLE_SRC := emu/console_win32.c $(BOARD_SRC)
CONSOLE_LIBS := -mwindows -lgdi32 -lwinmm -lcomdlg32 -lshell32
ASM_SRC := $(wildcard src/*.asm)

all: build/altair build/oscript.bin

build:
	mkdir -p build

build/altair: $(EMU_SRC) emu/*.h | build
	$(CC) $(CFLAGS) $(DB_CFLAGS) -o $@ $(EMU_SRC) $(DB_LIBS)

build/oscript.bin: $(ASM_SRC) tools/asm8080.py | build
	$(PYTHON) tools/asm8080.py src/main.asm -o $@ -x build/oscript.hex \
	    -l build/oscript.lst -s build/oscript.sym

emu/disasm_table.h: tools/gen_disasm.py tools/asm8080.py
	$(PYTHON) tools/gen_disasm.py

run: all
	build/altair -t scripts/basics.os build/oscript.bin

repl: all
	build/altair -s 01 build/oscript.bin

panel: all
	build/altair -p -t scripts/basics.os build/oscript.bin

db: all
	build/altair -t scripts/library.os build/oscript.bin

test: all
	sh tests/run_tests.sh

# Standalone executable: interpreter image embedded, C runtime linked statically.
EXE := $(if $(filter Windows_NT,$(OS)),.exe,)

build/rom_embed.h: build/oscript.bin tools/bin2h.py
	$(PYTHON) tools/bin2h.py build/oscript.bin $@

build/shell_embed.h: system/shell.os tools/bin2h.py
	$(PYTHON) tools/bin2h.py system/shell.os $@ shell_os

dist: build/rom_embed.h
	mkdir -p output/scripts
	$(CC) $(CFLAGS) -DEMBED_ROM -Ibuild $(DB_CFLAGS) -static -o output/objasm8$(EXE) $(EMU_SRC) $(DB_LIBS)
	cp build/oscript.bin build/oscript.hex output/
	cp scripts/*.os output/scripts/

# The game console (Windows): picture chip in a window, controller, cartridges.
console: build/rom_embed.h build/shell_embed.h
	mkdir -p output/games
	$(CC) $(CFLAGS) -Ibuild $(DB_CFLAGS) -static -o output/objasm8-console$(EXE) $(CONSOLE_SRC) \
	    $(DB_LIBS) $(CONSOLE_LIBS)
	cp games/*.os output/games/

clean:
	rm -rf build output

.PHONY: all run repl panel db test clean dist console
