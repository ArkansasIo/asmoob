# TILE SNAKE - a cartridge for the ObjASM-8 Console
#
# Steer the snake to the gems; each one makes it longer and faster.
# Don't hit the walls or yourself.     ARROWS steer, START begins.
# SELECT on the title screen goes back to the system menu.
#
# Shows off functions (def), a List used as a ring buffer for the body,
# for loops, elif and break.  Cells are numbered y * 32 + x.

Video.palette(1, 0, 48, 56, 63)
Video.palette(2, 0, 12, 8, 46)
Video.palette(3, 0, 21, 42, 23)

let ROOM = 300
let body = List.new(ROOM)
let best = 0

def walls()
  Video.cls()
  for x = 0 to 31
    Video.tile(x, 1, 128, 3)
    Video.tile(x, 29, 128, 3)
  end
  for y = 2 to 28
    Video.tile(0, y, 128, 3)
    Video.tile(31, y, 128, 3)
  end
end

def wait_start()
  while Pad.start() == 0
    if Pad.select()
      System.home()
    end
    Video.frame()
  end
  while Pad.start()
    Video.frame()
  end
end

def place_gem()
  while 1
    let gx = 1 + 30.random()
    let gy = 2 + 27.random()
    if Video.get(gx, gy) == 32
      Video.tile(gx, gy, 137, 1)
      return 0
    end
  end
end

def score_line(score)
  Video.text(1, 0, "SCORE " + score + "   BEST " + best + "   ", 0)
end

while 1
  walls()
  score_line(0)
  Video.text(11, 10, "TILE SNAKE", 1)
  Video.text(5, 14, "ARROWS STEER, EAT GEMS", 0)
  Video.text(10, 18, "PRESS START", 1)
  wait_start()
  Sound.tone(0, 660, 6)
  walls()
  score_line(0)

  let x = 16
  let y = 15
  let dx = 1
  let dy = 0
  let ndx = 1
  let ndy = 0
  for i = 0 to 2
    body.set(i, y * 32 + 14 + i)
    Video.tile(14 + i, y, 128, 2)
  end
  Video.tile(x, y, 131, 2)
  let h = 2
  let len = 3
  let timer = 0
  let delay = 8
  let score = 0
  place_gem()

  while 1
    if Pad.left() and dx == 0
      ndx = -1
      ndy = 0
    elif Pad.right() and dx == 0
      ndx = 1
      ndy = 0
    elif Pad.up() and dy == 0
      ndx = 0
      ndy = -1
    elif Pad.down() and dy == 0
      ndx = 0
      ndy = 1
    end
    timer = timer + 1
    if timer >= delay
      timer = 0
      dx = ndx
      dy = ndy
      Video.tile(x, y, 128, 2)
      x = x + dx
      y = y + dy
      let t = Video.get(x, y)
      if t == 137
        score = score + 1
        len = len + 1
        score_line(score)
        Sound.tone(0, 1046, 5)
        place_gem()
        if delay > 3 and score % 4 == 0
          delay = delay - 1
        end
      elif t != 32
        break
      else
        let p = body.get((h - len + 1 + ROOM) % ROOM)
        Video.tile(p % 32, p / 32, 32)
      end
      h = (h + 1) % ROOM
      body.set(h, y * 32 + x)
      Video.tile(x, y, 131, 2)
    end
    Video.frame()
  end

  Sound.noise(20, 14)
  Sound.tone(1, 147, 45, 10)
  if score > best
    best = score
  end
  Video.text(11, 13, "GAME OVER", 1)
  for k = 1 to 120
    Video.frame()
  end
end
