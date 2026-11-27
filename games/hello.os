# HELLO - the smallest ObjASM-8 Console cartridge
# Shows text, every built-in tile, and a sprite you move with the arrows.

Video.cls()
Video.text(9, 4, "HELLO, CONSOLE!", 1)
Video.text(6, 6, "ARROWS MOVE THE SHIP", 0)
let i = 0
while i < 13
  Video.tile(3 + i * 2, 12, 128 + i, i % 4)
  i = i + 1
end
Video.text(5, 14, "BUILT-IN TILES 128-140", 3)

let x = 124
let y = 160
while 1
  if Pad.left()
    x = x - 2
  end
  if Pad.right()
    x = x + 2
  end
  if Pad.up()
    y = y - 2
  end
  if Pad.down()
    y = y + 2
  end
  Video.sprite(0, x, y, 136)
  Video.frame()
end
