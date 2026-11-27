# HOME - the ObjASM-8 Console system menu
#
# Built into the console: it runs when no cartridge is inserted, and the
# Home key brings it back from any game.  It lists the games in the games
# folder next to the console program and boots the one you pick.
#   UP / DOWN choose      A or START play      B back

Video.palette(1, 0, 60, 56, 52)
Video.palette(2, 0, 15, 11, 6)
Video.palette(3, 0, 23, 22, 21)
Video.palette(4, 0, 63, 60, 48)

let items = List.new(0, 40)
let ngames = System.games(items)
items.push("TERMINAL")
items.push("SYSTEM INFO")
let count = items.length()
let ROWS = 9
let sel = 0
let top = 0

def wait(n)
  for i = 1 to n
    Video.frame()
  end
end

def border()
  Video.cls()
  for x = 0 to 31
    Video.tile(x, 0, 129, 2)
    Video.tile(x, 29, 129, 2)
  end
end

def boot_screen()
  border()
  Video.text(12, 11, "OBJASM-8", 1)
  Video.text(9, 13, "GAME  CONSOLE", 2)
  Video.text(7, 20, "8080 CPU  64K RAM", 3)
  Video.text(14, 22, "V" + System.version(), 3)
  for s = 120 to 0 step -4
    Video.scroll(0, s)
    Video.frame()
  end
  Sound.tone(0, 523, 8)
  wait(8)
  Sound.tone(0, 659, 8)
  wait(8)
  Sound.tone(0, 784, 8)
  Sound.tone(1, 392, 24, 6)
  wait(8)
  Sound.tone(0, 1046, 24)
  for i = 1 to 50
    if Pad.start() or Pad.a()
      break
    end
    Video.frame()
  end
end

def draw_row(i, hl)
  let name = items.get(i)
  let pal = 2
  if i < ngames
    name = name.upper()
    pal = 0
  end
  if hl
    pal = 1
  end
  Video.text(4, 6 + (i - top) * 2, name, pal)
end

def draw_items()
  for r = 0 to ROWS - 1
    Video.text(4, 6 + r * 2, "              ")
    if top + r < count
      draw_row(top + r, top + r == sel)
    end
  end
  let up = 32
  if top > 0
    up = 94
  end
  let dn = 32
  if top + ROWS < count
    dn = 118
  end
  Video.tile(27, 6, up, 3)
  Video.tile(27, 6 + (ROWS - 1) * 2, dn, 3)
end

def draw_menu()
  border()
  Video.text(2, 2, "OBJASM-8 HOME", 1)
  Video.text(22, 2, ngames + " GAMES", 3)
  for x = 1 to 30
    Video.tile(x, 4, 45, 3)
  end
  draw_items()
  if ngames == 0
    Video.text(2, 25, "NO GAMES IN THE GAMES FOLDER", 3)
  end
  Video.text(2, 27, "A/START PLAY  UP/DOWN CHOOSE", 3)
end

def info()
  border()
  Video.hide(0)
  Video.text(10, 3, "SYSTEM INFO", 1)
  Video.text(3, 7, "CPU      INTEL 8080", 0)
  Video.text(3, 9, "MEMORY   64K RAM, 8K VRAM", 0)
  Video.text(3, 11, "PICTURE  256X240, 64 COLORS", 0)
  Video.text(3, 13, "SPRITES  64 OF 8X8", 0)
  Video.text(3, 15, "SOUND    2 SQUARE + NOISE", 0)
  Video.text(3, 17, "GAMES    " + ngames, 0)
  Video.text(3, 19, "SYSTEM   OBJASM-8 V" + System.version(), 0)
  Video.text(3, 27, "B: BACK", 3)
  while Pad.b() == 0
    Video.text(3, 21, "UPTIME   " + System.seconds() + " S   ", 0)
    Video.frame()
  end
  while Pad.b()
    Video.frame()
  end
end

def launch()
  Sound.tone(0, 880, 4)
  Sound.tone(1, 1320, 8, 6)
  while Pad.start() or Pad.a()
    Video.frame()
  end
  if sel < ngames
    border()
    Video.hide(0)
    Video.text(11, 14, "LOADING", 1)
    Video.text(16 - items.get(sel).length() / 2, 16, items.get(sel).upper(), 0)
    wait(20)
    System.boot(sel)
  elif sel == ngames
    System.terminal()
  else
    info()
    draw_menu()
  end
end

boot_screen()
draw_menu()
let held = 0
while 1
  let u = Pad.up()
  let d = Pad.down()
  if u or d
    if held == 0 or held > 18
      let old = sel
      if u and sel > 0
        sel = sel - 1
      elif d and sel < count - 1
        sel = sel + 1
      end
      if sel != old
        Sound.tone(0, 1200, 2, 5)
        if sel < top
          top = sel
          draw_items()
        elif sel >= top + ROWS
          top = sel - ROWS + 1
          draw_items()
        else
          draw_row(old, 0)
          draw_row(sel, 1)
        end
      end
      if held > 18
        held = 14
      end
    end
    held = held + 1
  else
    held = 0
  end
  Video.sprite(0, 16 + System.frames() / 8 % 2 * 2, (6 + (sel - top) * 2) * 8, 62, 0)
  if Pad.start() or Pad.a()
    launch()
  end
  Video.frame()
end
