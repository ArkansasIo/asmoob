# lang.os - regression test for elif, for, break/continue, short-circuit
# and/or, functions, recursion, locals, List and the String methods
# elif
let n = 0
while n < 4
  if n == 0
    print "zero"
  elif n == 1
    print "one"
  elif n == 2
    print "two"
  else
    print "many"
  end
  n = n + 1
end
# for, step, break, continue
let s = ""
for i = 1 to 10
  if i == 3
    continue
  end
  if i == 8
    break
  end
  s = s + i
end
print "for " + s
s = ""
for j = 10 to 1 step -3
  s = s + j + " "
end
print "down " + s
for k = 5 to 1
  print "never"
end
let w = 0
while 1
  w = w + 1
  if w > 4
    break
  end
end
print "while break " + w
# nested loops with break in inner
let out = ""
for a = 1 to 3
  for b = 1 to 3
    if b == 2
      break
    end
    out = out + a + b + " "
  end
end
print "nested " + out
# short-circuit
let z = 0
if z != 0 and 10 / z > 1
  print "bad"
else
  print "short and ok"
end
if z == 0 or 10 / z > 1
  print "short or ok"
end
print (1 and 0) + " " + (0 or 7) + " " + (1 and 2 and 3)
def add(a, b)
  return a + b
end
def fact(n)
  if n <= 1
    return 1
  end
  return n * fact(n - 1)
end
def fib(n)
  if n < 2
    return n
  end
  return fib(n - 1) + fib(n - 2)
end
def greet(name)
  let msg = "hi " + name
  return msg.upper()
end
def nothing()
end
def findfirst(limit)
  for i = 1 to limit
    while 1
      if i * i > 20
        return i
      end
      break
    end
  end
  return -1
end
let g = 100
def bump()
  g = g + 1
  let g2 = 5
  return g2
end
print add(2, 3) + " " + fact(7) + " " + fib(15)
print greet("ada") + " " + nothing() + " " + findfirst(10)
print bump() + " " + g + " " + (add(1, add(2, 3)) * 2) + " " + add(fact(3), 10).max(12)
let x = 1
x = add(x, 10) + add(100, x)
print "x " + x
# lists
let xs = List.new(3)
xs.set(0, 10).set(1, 20).set(2, "hey")
print xs + " len " + xs.length() + " " + xs.get(1) + " " + xs.indexOf("hey") + " " + xs.indexOf(99)
let st = List.new()
for i = 1 to 5
  st.push(i * i)
end
print st + " pop " + st.pop() + " " + st
let tot = 0
for i = 0 to st.length() - 1
  tot = tot + st.get(i)
end
print "sum " + tot
let alias = st
alias.push(77)
print "shared " + st.length() + " " + (alias == st)
def sumlist(l)
  let t = 0
  for i = 0 to l.length() - 1
    t = t + l.get(i)
  end
  return t
end
print "sumlist " + sumlist(st) + " " + List.new(2, 10).length()
# strings
let t = "Hello, World"
print t.sub(7, 5) + "|" + t.sub(-3, 2) + "|" + t.sub(10, 99) + "|" + t.find("World") + " " + t.find("xyz")
print t.char(4) + t.char(99) + "|" + t.code() + " " + t.code(1) + " " + t.lower() + " " + "-42".toNumber() + " " + 65.chr() + 66.chr()
print fact(20 - 13) + " deep " + fib(10)
