# ObjASM-8 Console

The ObjASM-8 Console is the same 8080 machine and OScript ROM packaged as an 8-bit home game console. It adds a picture chip with tiles and sprites, a sound chip, a controller port, and a cartridge slot. Games are OScript programs (`.os` files) that use four built-in objects: `Video`, `Pad`, `Sound` and `System`. A system menu, itself written in OScript, starts when no cartridge is inserted.

The console runs on Windows as `output/objasm8-console.exe`. It is a single file with nothing to install.

## Playing

```
objasm8-console                         the system menu
objasm8-console games\starcatch.os      run a cartridge directly
objasm8-console --terminal              the OScript prompt
```

You can also drag a `.os` file onto the window, or press **Ctrl+O** to choose one.

## The system menu

With no cartridge, the console runs its system menu. It plays a boot animation and jingle, then lists every `.os` file in the `games` folder next to `objasm8-console.exe`, sorted by name. Drop a new cartridge into that folder and it shows up the next time the menu starts.

| Menu entry | What it does |
|---|---|
| a game | boots that cartridge |
| TERMINAL | the OScript prompt: type statements and run them one line at a time |
| SYSTEM INFO | the console's hardware, the number of games, the system version and the uptime |

Use UP/DOWN to choose (hold to repeat) and A or START to pick; B leaves SYSTEM INFO. The **Home** key brings the menu back from any game or the terminal, and the bundled games also return to it when you press SELECT on their title screens. The menu is `system/shell.os`, built into the executable when the console is compiled.

| Key | Controller |
|---|---|
| Arrow keys | D-pad |
| X | A |
| Z | B |
| Enter | START |
| Tab or Shift | SELECT |

An Xbox-style (XInput) gamepad also works: the D-pad or left stick, A, B/X, Start and Back.

| Key | Console |
|---|---|
| Home | back to the system menu |
| F5 | reset (restart the cartridge or menu) |
| F1 | show or hide the text terminal over the game |
| F2 | sound on or off |
| Ctrl+O | insert a cartridge |
| Esc | power off |

The title bar shows how much of each frame the game's CPU time uses. Above 100% the game slows down. That is the same "slowdown" old consoles had.

### Command-line options

| Option | Meaning |
|---|---|
| `-c MHz` | CPU clock, default 60 |
| `-s byte` | sense switches (hex) |
| `--terminal` | start in the OScript terminal instead of the system menu |
| `--shot file.bmp N` | run N frames without a window, save the picture, print the terminal text, exit |
| `--input LIST` | scripted controller for `--shot`, e.g. `50:08,56:00,70:80` means START at frame 50, release at 56, hold RIGHT from 70 (button bits in hex, see `Pad.state()`) |

| `--wav file.wav` | with `--shot`: record the sound to a WAV file |

`--shot` and `--wav` exist for testing cartridges automatically.

## The hardware

| Part | Description |
|---|---|
| CPU | Intel 8080. It runs at 60 MHz by default, because OScript is interpreted and a game needs many statements per frame. |
| Picture | 256 × 240 pixels at 60 frames a second |
| Background | a 32 × 30 map of 8 × 8 tiles; each cell picks one of 4 background palettes |
| Sprites | 64 sprites of 8 × 8, each with one of 4 sprite palettes, horizontal/vertical flip, and a behind-background flag |
| Tiles | 256 tiles × 4 colors, shared by background and sprites |
| Colors | 64: color number = red × 16 + green × 4 + blue, each level 0–3 |
| Controller | 8 buttons: A, B, SELECT, START, up, down, left, right |
| Sound | two square-wave channels (0, 1) and a noise channel (2); pitch in Hz, volume 0–15, note length in frames |
| Random | a hardware random-number port |
| Cartridge | an OScript program, read through the paper-tape reader at power-on |
| System board | lists and boots the cartridges in the games folder; frame and seconds clocks |

At power-on the tile memory already holds a font (tiles 32–127 are the ASCII characters) and 13 graphic tiles:

| Tile | Picture | Tile | Picture |
|---|---|---|---|
| 128 | solid, color 1 | 135 | star |
| 129 | solid, color 2 | 136 | ship |
| 130 | solid, color 3 | 137 | gem |
| 131 | ball | 138 | box outline |
| 132 | brick | 139 | face |
| 133 | checker | 140 | rock |
| 134 | heart | | |

The default palettes are:

| Palette | Colors 1–3 |
|---|---|
| 0 | white, gray, dark gray |
| 1 | red, orange, yellow |
| 2 | green, dark green, light green |
| 3 | blue, cyan, violet |

Sprite palettes 4–7 start with the same colors as 0–3. Color 0 of a background tile shows the backdrop, which is color 0 of palette 0. Color 0 of a sprite is transparent.

## OScript API

`Video` and `Pad` are global objects. Methods that have no result return the object itself, so calls can be chained: `Video.tile(1, 1, 65).tile(2, 1, 66)`.

### Video

| Call | Effect |
|---|---|
| `Video.cls()` | fill the map with blank tiles (palette 0) and hide all sprites |
| `Video.tile(x, y, tile)` | put a tile in map cell (x 0–31, y 0–29) |
| `Video.tile(x, y, tile, pal)` | the same, with background palette 0–3 |
| `Video.text(x, y, value)` | write `value.toString()` as tiles, continuing onto the next row past column 31 |
| `Video.text(x, y, value, pal)` | the same, in palette 0–3 |
| `Video.get(x, y)` | the tile number in a cell (useful for collisions with the background) |
| `Video.sprite(n, x, y, tile)` | place sprite n (0–63) with its top-left corner at pixel (x, y) |
| `Video.sprite(n, x, y, tile, attr)` | `attr` bits: 0–1 sprite palette (4–7), 5 behind background, 6 flip horizontally, 7 flip vertically |
| `Video.hide(n)` | take sprite n off the screen. Any y from 240 to 255 also hides a sprite. |
| `Video.palette(p, c0, c1, c2, c3)` | set palette p (0–3 background, 4–7 sprites); colors 0–63 |
| `Video.pattern(tile, "hex")` | redefine a tile's picture: 16 hex digits = 8 rows in color 1; 32 hex digits = plane 0 then plane 1 (color = plane0 + 2 × plane1) |
| `Video.scroll(x, y)` | scroll the background; it wraps around |
| `Video.frame()` | turn the display on and wait for the next frame |
| `Video.on()` / `Video.off()` | turn the display on or off. While it is off, the text terminal shows instead. |

Pixel coordinates and sprite numbers use their low 8 bits.

### Pad

| Call | Result |
|---|---|
| `Pad.up()`, `Pad.down()`, `Pad.left()`, `Pad.right()` | 1 while held, else 0 |
| `Pad.a()`, `Pad.b()`, `Pad.start()`, `Pad.select()` | 1 while held, else 0 |
| `Pad.state()` | all buttons as one number: A 1, B 2, SELECT 4, START 8, up 16, down 32, left 64, right 128 |

### Sound

| Call | Effect |
|---|---|
| `Sound.tone(ch, hz, frames)` | play a square wave on channel 0 or 1 for `frames` sixtieths of a second (0 = until stopped), at volume 10 |
| `Sound.tone(ch, hz, frames, vol)` | the same, with volume 0–15 |
| `Sound.noise(frames)` / `Sound.noise(frames, vol)` | a burst of noise on channel 2: crashes, explosions, footsteps |
| `Sound.off()` / `Sound.off(ch)` | stop all channels, or one |
| `Sound.playing(ch)` | 1 while channel `ch` is sounding |

A new note on a channel replaces the one playing there. Some useful pitches are 262 (C), 330 (E), 392 (G), 440 (A), 523 (high C) and 880 (high A). Notes play on while the program continues, so `Sound.tone(0, 880, 4)` in a game loop costs one statement.

### System

| Call | Result |
|---|---|
| `System.games(list)` | pushes the names of the games in the games folder onto `list` (names are cut to 12 characters, and only as many as fit are pushed) and returns how many it pushed |
| `System.boot(n)` | starts game n of that list, as if the cartridge were inserted |
| `System.home()` | back to the system menu |
| `System.terminal()` | the OScript terminal |
| `System.frames()` | frames shown since power-on, counting 0–32767 and starting again |
| `System.seconds()` | seconds since power-on |
| `System.version()` | the system version, e.g. `"1.0"` |

A game can call `System.home()` to offer a way back, for example on SELECT. On the text-only Altair there is no system board: `System.games()` finds nothing, the clocks read 0, and `boot`, `home` and `terminal` do nothing.

### Number.random

`n.random()` returns a number from 0 to n − 1. For example, `6.random() + 1` is a die roll.

## Writing a game

A cartridge is an ordinary OScript program with a loop that ends in `Video.frame()`:

```
Video.cls()
Video.text(10, 2, "MY GAME", 1)
let x = 124
while 1
  if Pad.left()
    x = x - 2
  end
  if Pad.right()
    x = x + 2
  end
  Video.sprite(0, x, 200, 136)
  Video.frame()
end
```

Guidelines:

* **Draw the background once and move sprites every frame.** Tiles stay where you put them, so redraw only what changes. Score text is a good example.
* **Keep comments and long blank runs out of the main loop.** The interpreter re-reads its program text every time it goes round a loop, so text inside the loop costs time.
* **Use functions and lists for groups of things.** `def` keeps repeated work in one place, and a `List` holds the positions of many objects (`games/snake.os` keeps the whole snake in one). A function call costs a few statements' worth of time, so a fast inner loop that repeats code is still quicker than one that calls a function per object. Up to 26 global variables are free for a game.
* **`and` and `or` short-circuit.** `if hit and lives > 0` doesn't test `lives` when `hit` is 0.
* **Watch the CPU figure in the title bar.** A busy main loop of about 40 statements uses roughly 60% of a frame at 60 MHz.

Errors stop the cartridge and show the message over the picture. Press F5 to restart.

Three cartridges come with the console:

* **`games/starcatch.os`:** catch falling stars and dodge rocks. It has a title screen, a score, lives, a best score and sound effects.
* **`games/snake.os`:** a tile snake that grows as it eats gems. It uses functions, a `List` ring buffer, `for`, `elif` and `break`.
* **`games/hello.os`:** the smallest one, with text, the built-in tiles and a sprite you steer.

## Ports, for 8080 programs

Programs written in 8080 assembly (load a `.bin` or `.hex` instead of a `.os`) can use the hardware directly:

| Port | Direction | Use |
|---|---|---|
| 40H, 41H | OUT | VRAM address, low then high byte |
| 42H | IN / OUT | VRAM data; the address increments after each access |
| 43H | IN | status: bit 7 = a frame was shown since the last read |
| 43H | OUT | control: bit 0 = display on |
| 44H, 45H | OUT | scroll X, scroll Y |
| 50H | IN | controller (bits as in `Pad.state()`) |
| 51H | IN | random byte |
| 60H | OUT | sound: select channel 0–2 |
| 61H, 62H | OUT | sound: frequency in Hz, low then high byte |
| 63H | OUT | sound: volume 0–15 |
| 64H | OUT | sound: length in frames (0 = until stopped); writing it starts the note |
| 65H | IN | sound: bit n = channel n is playing |
| 65H | OUT | sound: stop the channels whose bits are 1 |
| 70H | OUT | system: 1 = rescan the game list, 2 = go to the menu, 3 = open the terminal |
| 71H | IN | system: next character of the game list (names end with 0AH, the list ends with 0) |
| 72H | OUT | system: boot game n |
| 74H, 75H | IN | system: frame counter, low byte first (reading the low byte latches the high byte) |
| 76H, 77H | IN | system: seconds since power-on, low byte first |

| VRAM address | Contents |
|---|---|
| 0000H–0FFFH | tile patterns: 256 × 16 bytes (8 bytes plane 0, then 8 bytes plane 1; bit 7 is the left pixel) |
| 1000H–13BFH | tile map, 32 × 30 |
| 1400H–17BFH | map palettes, 32 × 30 (0–3) |
| 1800H–18FFH | sprites: 64 × (Y, X, tile, attributes) |
| 1900H–191FH | palettes: 8 × 4 color numbers |

The console's serial port A is the on-screen terminal. A program that polls it for a key pauses the frame until one is typed.
