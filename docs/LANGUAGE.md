# OScript language reference

OScript is line-oriented: one statement per line. `#` starts a comment, and blocks close with `end`.

## Grammar

```
program    := { statement NL }
statement  := 'let' NAME '=' expr          declare / assign
            | NAME '=' expr                assign
            | 'print' expr                 print expr.toString()
            | 'if' expr NL block { 'elif' expr NL block } [ 'else' NL block ] 'end'
            | 'while' expr NL block 'end'
            | 'for' NAME '=' expr 'to' expr [ 'step' expr ] NL block 'end'
            | 'break' | 'continue'          leave / restart the innermost loop
            | 'def' NAME '(' [ NAME { ',' NAME } ] ')' NL block 'end'
            | 'return' [ expr ]
            | expr                         e.g. a call for its effect
expr       := compare { ('and' | 'or') compare }
compare    := sum [ ('==' | '!=' | '<' | '>' | '<=' | '>=') sum ]
sum        := term { ('+' | '-') term }
term       := unary { ('*' | '/' | '%') unary }
unary      := '-' unary | 'not' unary | postfix
postfix    := primary { '.' NAME '(' [ args ] ')' }
primary    := NUMBER | STRING | NAME | NAME '(' [ args ] ')' | '(' expr ')'
args       := expr { ',' expr }
```

* Numbers are decimal literals, 16-bit signed (−32768…32767). Division truncates toward zero, and `%` takes the sign of the dividend.
* Strings use double quotes and support the escapes `\n`, `\t`, `\"` and `\\`. They hold at most 120 characters, and longer results are truncated.
* Truth values: `0` and `""` are false, and everything else is true. An empty List is false. Comparisons, `and`, `or` and `not` return `1` or `0`.
* `and` and `or` short-circuit: in `a and b`, `b` is not evaluated when `a` is false; in `a or b`, `b` is not evaluated when `a` is true. They have equal precedence and group left to right.
* Comparing values of different classes: `==` gives 0, `!=` gives 1, and `<`, `>`, `<=` and `>=` raise an error.
* Keywords: `let print if elif else end while for to step break continue def return and or not`. They can't be used as names.

## Loops

```
for i = 1 to 10            # 1, 2, ... 10
for i = 10 to 0 step -2    # 10, 8, ... 0
while lives > 0
  if paused
    continue               # back to the condition
  end
  if quit
    break                  # out of the loop
  end
end
```

`for` counts the variable from the first value to the limit, inclusive, adding `step` (default 1, never 0) each time. A loop whose start is already past the limit runs zero times. The limit and step are evaluated once. `break` and `continue` act on the innermost loop, and can't cross a function call.

## Functions

```
def fact(n)
  if n <= 1
    return 1
  end
  return n * fact(n - 1)
end

print fact(7)              # 5040
```

* **Defining:** a `def` statement records the function when it runs, so define functions before calling them; a program usually defines them all at the top. Defining a name again replaces it. Up to 24 functions.
* **Calling:** `name(args)`, with the `(` directly after the name and no space. A call is an expression, so `print add(1, 2) * 3` works, and a call on its own line runs it for its effect.
* **Arguments:** the number of arguments must match the parameters. Arguments are copied into the parameters (value semantics, like assignment).
* **Results:** `return expr` ends the function with that value, from anywhere inside it, including inside loops. `return` alone, or running off the `end`, returns 0.
* **Variables:** parameters and variables created with `let` inside a function are local and disappear when it returns. Reading a name looks at the function's locals first, then at the globals. A plain assignment `x = …` updates a local if one exists, otherwise an existing global, and otherwise creates a local.
* **Recursion:** works, up to 24 nested calls. All running functions share 46 local variable slots.

## Classes

```
Object
 ├── Number      abs()  max(n)  min(n)  random()  chr()
 ├── String      length()  upper()  lower()  sub(i, n)  find(s)  char(i)  code([i])  toNumber()
 ├── Class       new(...)  name()
 ├── List        get(i)  set(i, v)  length()  push(v)  pop()  clear()  indexOf(v)
 ├── Database    connect(host, user, password, db)  query(sql)  exec(sql)  escape(text)  close()
 ├── ResultSet   next()  get(col)  getInt(col)  close()
 ├── Video       cls()  tile()  text()  get()  sprite()  hide()  palette()  pattern()  scroll()  frame()  on()  off()
 ├── Pad         up()  down()  left()  right()  a()  b()  start()  select()  state()
 ├── Sound       tone(ch, hz, frames [, vol])  noise(frames [, vol])  off([ch])  playing(ch)
 └── System      games(list)  boot(n)  home()  terminal()  frames()  seconds()  version()
```

`Video`, `Pad`, `Sound` and `System` are global objects for the game console's picture chip, controller, sound chip and system board; [CONSOLE.md](CONSOLE.md) describes them. `List`, `Database` and `Object` are global class objects.

`Klass.new(args…)` makes an instance. If the class has an `init` method, the arguments go to it (a constructor); otherwise `new` takes no arguments.

Every class inherits these methods from `Object`:

| method | result |
|---|---|
| `toString()` | String form, the same thing `print` uses |
| `className()` | e.g. `"Number"` |
| `isA("Name")` | 1 if the object is that class or a subclass of it |
| `equals(other)` | 1 if the objects compare equal |

Operators are virtual methods of the left operand's class:

| operator | Number | String | List | others |
|---|---|---|---|---|
| `+` | addition, or concatenation if the right side isn't a Number | concatenation (the right side is converted with `toString`) | concatenation | error |
| `- * / %` | arithmetic | error | error | error |
| `== <` … | numeric order | byte-wise order | `==` means the same list | `==` means the same object |

### Number and String methods

| call | result |
|---|---|
| `n.random()` | a number from 0 to n − 1 (0 if n ≤ 0) |
| `n.chr()` | a one-character String with character code n, e.g. `65.chr()` is `"A"` |
| `s.sub(i, n)` | n characters starting at position i (from 0), clipped to the string |
| `s.find(t)` | the position of the first `t` in `s`, or −1 |
| `s.char(i)` | the character at position i as a String, or `""` past the end |
| `s.code()`, `s.code(i)` | the character code at position 0 or i, or −1 past the end |
| `s.lower()`, `s.upper()` | a lower- or upper-case copy |
| `s.toNumber()` | the decimal number at the start of `s` (an optional `-`, then digits), or 0 |

### List

```
let xs = List.new()          # empty, room for 16 items
let ys = List.new(10)        # 10 items, all 0
let zs = List.new(5, 50)     # 5 items, room for 50
xs.push(3)
xs.push("abc")
print xs                     # [3, abc]
print xs.get(0) + ys.length()
```

| call | effect |
|---|---|
| `l.get(i)` | the item at index i (from 0) |
| `l.set(i, v)` | replace item i; returns the list, so calls chain |
| `l.length()` | the number of items |
| `l.push(v)` | add v at the end (error when the list is full) |
| `l.pop()` | remove the last item and return it |
| `l.clear()` | remove all items |
| `l.indexOf(v)` | the first index whose item equals v, or −1 |

* **What fits:** an item can be any object of up to 16 bytes: a Number, a String of up to 12 characters, another List, or `Video`/`Pad`/`Sound`.
* **Shared storage:** a List value is a reference. `let b = a` makes `b` share `a`'s items, and `a == b` is 1.
* **Memory:** all lists together hold about 560 items. Storage is taken when a list is made and is never given back, so make lists once, at the start of a program, not inside a loop.

### Database and ResultSet

Create a connection with `Database.new()`.

| call | returns | notes |
|---|---|---|
| `db.connect(h, u, p, d)` | 1 | |
| `db.query(sql)` | ResultSet | for any statement that returns rows, including `CALL` |
| `db.exec(sql)` | Number | affected rows |
| `db.escape(s)` | String | escapes `s` for use inside a quoted SQL literal |
| `rs.next()` | 1 or 0 | moves to the next row |
| `rs.get(col)` | String | `col` is a column index (from 0) or a column name; SQL NULL comes back as `"NULL"` |
| `rs.getInt(col)` | Number | |

Database errors (SQL errors, `SIGNAL`ed messages, permission errors) become OScript runtime errors.

## Modes

* **PROGRAM:** the whole tape is the program. An error prints `?ERROR in line N: …` and halts the CPU with A = EEH.
* **IMMEDIATE:** each line you type runs as its own one-line program, and errors return you to the `>` prompt. Blocks (`if`, `while`, `for`, `def`) need several lines, so use PROGRAM mode for them. Variables and lists stay from line to line.

## Limits

* 32 global variables, of which 7 are taken by `List`, `Database`, `Object`, `Video`, `Pad`, `Sound` and `System`.
* Only the first 8 characters of a name count.
* 24 functions, 24 nested calls, 46 local variables across all running calls.
* 8 arguments per call.
* Strings of up to 120 characters; List items of up to 16 bytes.

## Errors

```
?ERROR in line 3: division by zero
?ERROR in line 2: no such method 'frob'
?ERROR in line 7: undefined function 'shoot'
?ERROR in line 4: list index out of range
?ERROR in line 1: database: 'item is not available'
```
