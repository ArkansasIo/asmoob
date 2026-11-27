# Machine, memory and module reference

## Emulated components (emu/)

| file | component | notes |
|---|---|---|
| `cpu8080.c` | Intel 8080 CPU board | full documented set plus undocumented aliases; cycle counts; status lines |
| `bus.c` | S-100 backplane + RAM cards | 4K cards up to 64K; empty slots read FFH; write-protect range |
| `sio2.c` | MITS 88-2SIO (2× MC6850 ACIA) | port A = terminal, port B = MySQL "modem" |
| `tape.c` | paper tape reader | loads OScript source |
| `panel.c` | front panel | lights, sense switches, output LEDs, EXAMINE/DEPOSIT/STEP/RUN, disassembler |
| `dbbridge.c` | MySQL bridge | the far end of serial port B |
| `vdp.c` | game console picture chip, controller and random ports | see [CONSOLE.md](CONSOLE.md) |
| `apu.c` | game console sound chip | 2 square waves + noise, timed in frames |
| `main.c` | power-on, modes | RUN / PANEL / TRACE |
| `console_win32.c` | the game console (Windows) | window, 60 Hz frame loop, controller, on-screen terminal, cartridges, system board, built-in menu |

## I/O ports

| port | in | out |
|---|---|---|
| 06H | tape status: bit 0 = byte ready, bit 1 = end of tape | — |
| 07H | tape data | — |
| 10H | console ACIA status: bit 0 = RDRF, bit 1 = TDRE | (control, ignored) |
| 11H | console data | console data |
| 12H | link ACIA status: bit 0 = reply byte waiting, bit 1 = TDRE | (control, ignored) |
| 13H | link data (reply) | link data (request) |
| 40H–45H | console picture chip (VRAM data, status) | VRAM address, data, control, scroll — see [CONSOLE.md](CONSOLE.md) |
| 50H | controller buttons | — |
| 51H | random byte | — |
| 60H–65H | sound chip: channels playing (65H) | channel, frequency, volume, length, stop — see [CONSOLE.md](CONSOLE.md) |
| 70H–77H | system board: game list, frame and seconds clocks (0 without a console) | command, boot game n |
| FFH | sense switches A15–A8 | output LEDs |

## Memory map (src/main.asm)

| address | use |
|---|---|
| 0000H–2605H | interpreter code and tables (about 9.3 KB) |
| 2606H– | interpreter globals (`DS`), including the function table and return buffer |
| 4000H–7EFFH | program text loaded from tape |
| 8000H–907FH | variable table: 32 slots × (8-byte name + 124-byte object) |
| 9100H–AFFFH | scratch heap, cleared at every statement (down to the running function's floor) |
| B000H–C7FFH | function parameters and locals: 46 slots like the global ones |
| C800H–EAFFH | List storage (about 560 items of 16 bytes) |
| EB00H–EEFFH | variable cache: text position → variable slot, cleared when new program text starts |
| F000H–F2FFH | line, link, token, number and name buffers |
| …–FFFFH | stack (SP starts at 0000H, so the first push lands at FFFEH) |

## Modules (src/)

| module | contents |
|---|---|
| `main` | entry, memory map, PROGRAM/IMMEDIATE mode selection, RAM globals |
| `bios` | drivers: console, paper tape, MySQL link |
| `math16` | 16-bit negate/subtract/compare/multiply/divide, itoa/atoi |
| `heap` | bump allocator |
| `object` | object model: `VCALL`, `FIND_METHOD`, `IS_A`, class `Object`, error reporting |
| `number` | class `Number` |
| `string` | class `String` |
| `classobj` | class `Class`; publishes the global class objects |
| `database` | classes `Database` and `ResultSet`; the link command layer |
| `video` | game console: classes `Video`, `Pad` and `Sound`, `Number.random`; publishes those three objects |
| `list` | class `List` |
| `system` | class `System`: the console's game list, booting and clocks |
| `vars` | variable table with value semantics, and the variable cache |
| `lexer` | on-the-fly tokenizer |
| `interp` | statements, loops, functions and the recursive-descent expression evaluator |
| `messages` | names and message text |

Calling convention: HL holds the object, DE the second operand, A a small result. Every routine may clobber registers unless its header comment says otherwise. Method handlers receive HL = self, with `ARGC`/`ARGV` holding the arguments, and return the result object in HL.

## Class descriptor (virtual table)

```
+0  DW name        +6  DW toString     +12 DW compare   -> A = 0 eq, 1 lt, 2 gt, 3 n/a
+2  DW parent      +8  DW add (+)      +14 DW truthy    -> A = 0/1
+4  DW size        +10 DW arith        +16 DW methods   -> DW name, handler, ..., 0
                       (op in OPCODE)
```

`size = 0` marks a variable-sized object (String: length + 4).

## MySQL link protocol (88-2SIO port B)

The 8080 sends one request line and gets back one reply line: either `OK <payload>` or `ER <message>`. A reply is at most 120 characters.

| request | meaning | reply payload |
|---|---|---|
| `O host⇥user⇥pass⇥db` | connect | `1` |
| `Q sql` | run a query and keep its result set | column count |
| `X sql` | execute | affected rows |
| `N` | next row | `1` or `0` |
| `G col` | column by index or name | value text |
| `S text` | escape a literal | escaped text |
| `F` / `Z` | free the result set / close the connection | `0` |

Run with `-D` to watch the traffic.

## Assembler (tools/asm8080.py)

Supports Intel mnemonics and the directives `ORG EQU SET DB DW DS INCLUDE MODULE ENDMODULE END`. Labels starting with `.` are local to the previous global label. Expressions take `+ - * / % & | ^ ~ << >>`, `$`, `'c'`, `LOW()` and `HIGH()`, and numbers in the forms `0FFH`, `0x1F`, `$1F` and `1010B`.

Outputs: `-o` binary, `-x` Intel HEX, `-l` listing, `-s` symbol map grouped by module. The emulator loads either `.bin` or `.hex`.

## Functions and loops in the interpreter

The interpreter executes the program text directly, so functions and loops keep their state on the 8080 stack:

* **Call frame:** a function call pushes the caller's context (where to continue, heap floor, locals, loop frame, assignment target), and `RETSP` points at it. `return` loads SP from `RETSP`, which also drops whatever nested `if`/`while`/`for` statements had pushed, then restores the caller.
* **Heap floor:** each statement empties the scratch heap only down to `HEAPBASE`. A call raises the floor to the current top, so the caller's half-evaluated expression survives the function's statements. The result is copied through `RETBUF` back onto the caller's heap.
* **Locals:** they live in their own slot area; `LOCBASE` and `LOCCNT` describe the running function's slots. The variable cache (text position → slot) is used only at top level, because inside a function the same text means a different local on every call.
* **Loop frame:** a loop pushes a frame holding its continue and break handlers and the enclosing `LOOPSP`. `break` and `continue` load SP from `LOOPSP` and jump to a handler. A call clears `LOOPSP`, so they can't leave a function.
