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

EMU_SRC := emu/main.c emu/cpu8080.c emu/bus.c emu/sio2.c emu/tape.c emu/panel.c emu/dbbridge.c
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

clean:
	rm -rf build

.PHONY: all run repl panel db test clean
