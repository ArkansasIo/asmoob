# ObjASM-8 Console

The ObjASM-8 Console is the same 8080 machine and OScript ROM packaged as an 8-bit home game console. It adds a picture chip with tiles and sprites, a controller port, and a cartridge slot. Games are OScript programs (`.os` files) that use two new built-in objects, `Video` and `Pad`.

The console runs on Windows as `output/objasm8-console.exe`. It is a single file with nothing to install.

## Playing

```
objasm8-console games\starcatch.os      run a cartridge
objasm8-console                         no cartridge: an on-screen OScript prompt
```

You can also drag a `.os` file onto the window, or press **Ctrl+O** to choose one.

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
| F5 | reset (restart the cartridge) |
| F1 | show or hide the text terminal over the game |
| Ctrl+O | insert a cartridge |
| Esc | power off |

The title bar shows how much of each frame the game's CPU time uses. Above 100% the game slows down. That is the same "slowdown" old consoles had.

### Command-line options

| Option | Meaning |
|---|---|
| `-c MHz` | CPU clock, default 60 |
| `-s byte` | sense switches (hex) |
| `--shot file.bmp N` | run N frames without a window, save the picture, print the terminal text, exit |
| `--input LIST` | scripted controller for `--shot`, e.g. `50:08,56:00,70:80` means START at frame 50, release at 56, hold RIGHT from 70 (button bits in hex, see `Pad.state()`) |

`--shot` exists for testing cartridges automatically.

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
| Random | a hardware random-number port |
| Cartridge | an OScript program, read through the paper-tape reader at power-on |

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
* **Repeat code for each object.** OScript has no arrays or functions, so each object needs its own variables (`s1x`, `s1y`, `s2x`, …). Up to 28 variables are free for a game.
* **Remember `and` and `or` evaluate both sides.** Write `if Pad.left() and x > 0` freely, but don't rely on short-circuiting.
* **Watch the CPU figure in the title bar.** A busy main loop of about 40 statements uses roughly 60% of a frame at 60 MHz.

Errors stop the cartridge and show the message over the picture. Press F5 to restart.

`games/starcatch.os` is a complete example with a title screen, three falling stars, two rocks, a score, lives and a best score. `games/hello.os` is the smallest one.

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

| VRAM address | Contents |
|---|---|
| 0000H–0FFFH | tile patterns: 256 × 16 bytes (8 bytes plane 0, then 8 bytes plane 1; bit 7 is the left pixel) |
| 1000H–13BFH | tile map, 32 × 30 |
| 1400H–17BFH | map palettes, 32 × 30 (0–3) |
| 1800H–18FFH | sprites: 64 × (Y, X, tile, attributes) |
| 1900H–191FH | palettes: 8 × 4 color numbers |

The console's serial port A is the on-screen terminal. A program that polls it for a key pauses the frame until one is typed.
