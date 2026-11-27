# STAR CATCHER - a cartridge for the ObjASM-8 Console
#
# Catch the falling stars with your ship and dodge the rocks.
#   LEFT / RIGHT  move the ship        START  begin a game
#   SELECT on the title screen goes back to the system menu
# Sound: a chime for each star, a crash when a rock hits.
#
# Sprites: 0 = ship, 1-3 = stars, 4-5 = rocks.  Built-in tiles used:
#   132 brick, 134 heart, 135 star, 136 ship, 140 rock, 46 "." for the sky

Video.palette(1, 0, 48, 36, 58)
Video.palette(2, 0, 60, 56, 48)
Video.palette(3, 0, 21, 42, 23)
Video.palette(4, 0, 63, 48, 15)
Video.palette(5, 0, 60, 56, 63)
Video.palette(6, 0, 36, 21, 42)
let best = 0

while 1
  Video.cls()
  let k = 0
  while k < 40
    Video.tile(32.random(), 2 + 25.random(), 46, 3)
    k = k + 1
  end
  k = 0
  while k < 32
    Video.tile(k, 28, 132, 1)
    Video.tile(k, 29, 132, 1)
    k = k + 1
  end
  Video.text(10, 8, "STAR CATCHER", 2)
  Video.text(8, 12, "CATCH THE STARS", 0)
  Video.text(8, 14, "DODGE THE ROCKS", 0)
  Video.text(10, 19, "PRESS START", 2)
  Video.text(11, 23, "BEST " + best, 0)
  Video.sprite(0, 124, 208, 136, 0)
  while Pad.start() == 0
    if Pad.select()
      System.home()
    end
    Video.frame()
  end
  while Pad.start()
    Video.frame()
  end
  Sound.tone(0, 660, 6)

  Video.text(8, 8, "                ")
  Video.text(8, 12, "                ")
  Video.text(8, 14, "                ")
  Video.text(8, 19, "                ")
  Video.text(8, 23, "                ")
  Video.text(1, 0, "SCORE 0", 0)
  Video.tile(27, 0, 134, 1)
  Video.tile(28, 0, 134, 1)
  Video.tile(29, 0, 134, 1)
  let score = 0
  let lives = 3
  let spd = 2
  let px = 124
  let s1x = 8 + 232.random()
  let s1y = 0
  let s2x = 8 + 232.random()
  let s2y = 72
  let s3x = 8 + 232.random()
  let s3y = 144
  let r1x = 8 + 232.random()
  let r1y = 0
  let r2x = 8 + 232.random()
  let r2y = 110

  while lives > 0
    if Pad.left() and px > 6
      px = px - 3
    end
    if Pad.right() and px < 242
      px = px + 3
    end
    Video.sprite(0, px, 208, 136, 0)
    s1y = s1y + spd
    if s1y > 198 and (s1x - px).abs() < 10
      score = score + 1
      Sound.tone(0, 880, 4)
      Video.text(7, 0, score)
      s1y = 216
    end
    if s1y > 214
      s1y = 0
      s1x = 8 + 232.random()
    end
    Video.sprite(1, s1x, s1y, 135, 1)
    s2y = s2y + spd
    if s2y > 198 and (s2x - px).abs() < 10
      score = score + 1
      Sound.tone(0, 880, 4)
      Video.text(7, 0, score)
      s2y = 216
    end
    if s2y > 214
      s2y = 0
      s2x = 8 + 232.random()
    end
    Video.sprite(2, s2x, s2y, 135, 1)
    s3y = s3y + spd
    if s3y > 198 and (s3x - px).abs() < 10
      score = score + 1
      Sound.tone(0, 880, 4)
      Video.text(7, 0, score)
      s3y = 216
    end
    if s3y > 214
      s3y = 0
      s3x = 8 + 232.random()
    end
    Video.sprite(3, s3x, s3y, 135, 1)
    r1y = r1y + spd + 1
    if r1y > 198 and (r1x - px).abs() < 8
      lives = lives - 1
      Sound.noise(15, 12)
      Video.tile(27 + lives, 0, 32)
      r1y = 216
    end
    if r1y > 214
      r1y = 0
      r1x = 8 + 232.random()
    end
    Video.sprite(4, r1x, r1y, 140, 2)
    r2y = r2y + spd + 1
    if r2y > 198 and (r2x - px).abs() < 8
      lives = lives - 1
      Sound.noise(15, 12)
      Video.tile(27 + lives, 0, 32)
      r2y = 216
    end
    if r2y > 214
      r2y = 0
      r2x = 8 + 232.random()
    end
    Video.sprite(5, r2x, r2y, 140, 2)
    spd = 2 + score / 8
    if spd > 6
      spd = 6
    end
    Video.frame()
  end

  k = 1
  while k < 6
    Video.hide(k)
    k = k + 1
  end
  if score > best
    best = score
  end
  Video.text(11, 12, "GAME OVER", 1)
  Sound.tone(1, 196, 40, 12)
  k = 0
  while k < 90
    Video.frame()
    k = k + 1
  end
end
