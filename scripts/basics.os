# basics.os - a tour of OScript on the 8080
print "--- numbers (16-bit) ---"
let a = 17
let b = 5
print a + b
print a - b
print a * b
print a / b
print a % b
print -a / b
print (a + b) * 2
print 0 - 32768 + 1
print "abs: " + (0 - 12).abs()
print "max: " + a.max(b) + ", min: " + a.min(b)

print "--- strings ---"
let name = "altair"
print "Hello, " + name.upper() + "!"
print "length = " + name.length()
print "tab\there, quote \"ok\""

print "--- objects ---"
print a.className()
print name.className()
print Database.className() + " " + Database.name()
print "isA Number: " + a.isA("Number")
print "isA Object: " + a.isA("Object")
print "isA String: " + a.isA("String")
print "equals: " + name.equals("altair")
print a.toString() + b.toString()
let o = Object.new()
print o

print "--- control flow ---"
let i = 1
while i <= 15
  if i % 15 == 0
    print "FizzBuzz"
  else
    if i % 3 == 0
      print "Fizz"
    else
      if i % 5 == 0
        print "Buzz"
      else
        print i
      end
    end
  end
  i = i + 1
end

if a > b and not (b == 0)
  print "logic ok"
end
if "abc" < "abd" or 0
  print "string compare ok"
end
if a == "17"
  print "wrong"
else
  print "Number 17 is not String 17"
end
