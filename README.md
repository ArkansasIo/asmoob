# ObjASM-8

An 8-bit, object-oriented scripting system for an **Altair 8800–style computer**:

* **OScript**, an object-oriented scripting language, with its interpreter written in **Intel 8080 assembly**. The interpreter is split into 16 source modules.
* An **Altair 8800 emulator** built from separate hardware components: the 8080 CPU, memory cards, the 88-2SIO serial card, a paper-tape reader, and a front panel with run, panel and trace modes.
* A **MySQL database designed with object-oriented ideas**. The 8080 reaches it through a "modem" wired to the second serial port.
* **asm8080**, a two-pass 8080 assembler that supports modules, written for this project.
* The **ObjASM-8 Console**: the same machine packaged as an 8-bit game console, with a tile-and-sprite picture chip, a sound chip, a controller, OScript cartridges and a system menu that lists and boots them. See [docs/CONSOLE.md](docs/CONSOLE.md).

```
 ┌──────────────────────── emulated Altair 8800 (S-100 bus) ───────────────────────┐
 │  8080 CPU ── 64K memory cards ── front panel (switches/lights, modes)            │
 │      │                                                                           │
 │      ├── paper tape reader  (06H/07H)  ◄── scripts/*.os                          │
 │      ├── 88-2SIO port A     (10H/11H)  ◄─► your terminal                         │
 │      └── 88-2SIO port B     (12H/13H)  ◄─► MySQL bridge ◄─► MySQL / MariaDB      │
 └──────────────────────────────────────────────────────────────────────────────────┘
```

## Quick start

```sh
make                      # builds build/altair (emulator) and build/oscript.bin (8080 image)
make run                  # PROGRAM mode: loads scripts/basics.os from paper tape
make repl                 # IMMEDIATE mode: sense switch A8 up, type statements
make panel                # interactive front panel (examine / deposit / step / run)
make test                 # regression tests
make console              # Windows: output/objasm8-console.exe + games/
```

On Windows with WinLibs/MinGW, use `mingw32-make CC=gcc PYTHON=python NOMYSQL=1 …`. Then `output\objasm8-console.exe` starts the console's system menu, which lists the games in `output\games`.

The emulator is plain C99. The build finds a MySQL or MariaDB client library on its own (`mysql_config` / `mariadb_config`). Without one, `make NOMYSQL=1` builds an emulator whose database link answers with an error.

### Database demo

```sh
mysql -u root -p < sql/schema.sql     # tables, procedures, views (drops + recreates the DB)
mysql -u root -p < sql/00_setup.sql   # the 'altair' account (password altair8800)
mysql -u root -p < sql/seed.sql       # sample objects
make db                               # runs scripts/library.os on the Altair
```

## Operating modes

| Where | Mode | How to select |
|---|---|---|
| Machine | **RUN** | default: power on, run from 0000H until HLT, then print the panel |
| Machine | **PANEL** | `-p`: front-panel console (`e`xamine, `d`eposit, `s`tep, `r`un, `sw`itches, `p`rotect, `l`ist…) |
| Machine | **TRACE** | `-T`: disassembles every instruction to stderr |
| Interpreter | **PROGRAM** | sense switch A8 down and a tape mounted (`-t file.os`) |
| Interpreter | **IMMEDIATE** | sense switch A8 up (`-s 01`), or no tape mounted |

When it halts, the accumulator shows **00H** for a clean stop and **EEH** for an error stop. The emulator turns these into exit codes 0 and 1. While a program runs, the output LEDs count the statements executed.

Other machine options: `-m kb` (installed RAM in 4K cards), `-P lo-hi` (write-protect), `-D` (log database link traffic), `-n count` (instruction limit).

## OScript in 30 seconds

```
let db = Database.new()                      # classes are objects
db.connect("localhost", "altair", "altair8800", "objasm_library")
let rs = db.query("SELECT class_name, description FROM v_items")
while rs.next()
  print rs.get("class_name") + ": " + rs.get("description")
end
print 17.max(5) + " " + "abc".upper() + " " + 3.isA("Object")

def fact(n)                                  # functions, recursion
  if n <= 1
    return 1
  end
  return n * fact(n - 1)
end
let xs = List.new()                          # lists
for i = 1 to 5
  xs.push(fact(i))
end
print xs                                     # [1, 2, 6, 24, 120]
```

See [docs/LANGUAGE.md](docs/LANGUAGE.md) for the grammar and the class reference. See [docs/HARDWARE.md](docs/HARDWARE.md) for the memory map, I/O ports, the object model in assembly, and the database link protocol.

## Object-oriented design

**In 8080 assembly.** Every object starts with a pointer to its *class descriptor*, which doubles as the virtual table:

```
class descriptor:  name | parent | size | toString | add | arith | compare | truthy | methods
```

* Operators such as `+`, `-` and `<` are **virtual calls** through the left operand's table (`VCALL`).
* `.method()` calls use **dynamic dispatch**. `FIND_METHOD` searches the class's method table, then each parent's, so the lookup follows **single inheritance**.
* `Object` is the root class. `Number`, `String`, `Class`, `Database` and `ResultSet` all extend it, so they **inherit** `toString`, `className`, `isA` and `equals`.
* Classes are first-class objects of class `Class`, so you create instances with `Database.new()`.
* `Number + String` dispatches to string concatenation, which is polymorphism on the right operand.

**In MySQL** (`sql/schema.sql`):

* Abstract base tables `person` and `library_item` have subclass tables `member`/`staff` and `book`/`dvd`/`magazine`. This is class-table inheritance.
* A **discriminator column**, held in place by a composite foreign key plus a `CHECK` constraint, records each object's runtime class. Triggers stop an object from changing its class.
* **Constructors** (`book_new`, `member_new`, …) and a **destructor** (`item_delete`) are transactional procedures.
* **Methods** (`item_checkout`, `item_return`), a **virtual method** (`item_describe`, which dispatches on the runtime type) and **static members** (`loan_policy`) are built in.
* **Polymorphic views** (`v_items`, `v_people`, `v_active_loans`) present one interface across the subclasses. **Reflection** comes from `class_meta` / `v_class_hierarchy`.
* **Encapsulation**: the `altair` account can only use DML and `EXECUTE`. A script that tries `DROP TABLE` gets a permission error.

## Project layout

```
src/        8080 modules: main bios math16 heap object number string classobj
            database video list system vars lexer interp messages
emu/        emulator: cpu8080 bus sio2 tape terminal panel dbbridge vdp main
            console_win32 (game console), font.h, generated disasm_table.h
tools/      asm8080.py (assembler), gen_disasm.py, bin2h.py (embeds the ROM)
sql/        schema.sql, 00_setup.sql, seed.sql
scripts/    basics.os (language tour), library.os (MySQL demo)
games/      console cartridges: starcatch.os, snake.os, hello.os
system/     shell.os: the console's system menu, built into the executable
tests/      run_tests.sh, expected output, CP/M harness for CPU diagnostics
docs/       LANGUAGE.md, HARDWARE.md, CONSOLE.md
```

## Verification

* **CPU core:** passes TST8080, 8080PRE and CPUTEST. It also passes all 25 groups of Ian Bartholomew's exhaustive **8080EXM** exerciser, run with `tests/cpm_harness.c`; see `tests/cputests/README.md`.
* **Interpreter:** `scripts/basics.os` matches `tests/expected/basics.out`. `scripts/library.os` runs against MariaDB 10.11.

## Limits (by design, for 8 bits)

* Numbers are 16-bit signed.
* Strings hold at most 120 characters.
* There are 32 global variables, and only the first 8 characters of a name count.
* There are 24 functions and 24 nested calls, with 46 local variables shared by all running calls.
* Calls take up to 8 arguments.
* All lists together hold about 560 items of up to 16 bytes, and list storage is never freed.
* There is one database connection and one open result set at a time.
* Temporary objects live on a heap that is cleared at every statement. Assignment copies a value into its variable slot (value semantics), so no garbage collector is needed. Lists are the exception: copies share their storage.
