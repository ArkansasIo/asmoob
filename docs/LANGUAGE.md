# OScript language reference

OScript is line-oriented: one statement per line. `#` starts a comment, and blocks close with `end`.

## Grammar

```
program    := { statement NL }
statement  := 'let' NAME '=' expr          declare / assign
            | NAME '=' expr                assign
            | 'print' expr                 print expr.toString()
            | 'if' expr NL block [ 'else' NL block ] 'end'
            | 'while' expr NL block 'end'
            | expr                         e.g. a method call for its effect
expr       := compare { ('and' | 'or') compare }
compare    := sum [ ('==' | '!=' | '<' | '>' | '<=' | '>=') sum ]
sum        := term { ('+' | '-') term }
term       := unary { ('*' | '/' | '%') unary }
unary      := '-' unary | 'not' unary | postfix
postfix    := primary { '.' NAME '(' [ expr { ',' expr } ] ')' }
primary    := NUMBER | STRING | NAME | '(' expr ')'
```

* Numbers are decimal literals, 16-bit signed (−32768…32767). Division truncates toward zero, and `%` takes the sign of the dividend.
* Strings use double quotes and support the escapes `\n`, `\t`, `\"` and `\\`. They hold at most 120 characters, and longer results are truncated.
* Truth values: `0` and `""` are false, and everything else is true. Comparisons, `and`, `or` and `not` return `1` or `0`.
* Comparing values of different classes: `==` gives 0, `!=` gives 1, and `<`, `>`, `<=` and `>=` raise an error.

## Classes

```
Object
 ├── Number      abs()  max(n)  min(n)  random()
 ├── String      length()  upper()
 ├── Class       new()  name()
 ├── Database    connect(host, user, password, db)  query(sql)  exec(sql)  escape(text)  close()
 ├── ResultSet   next()  get(col)  getInt(col)  close()
 ├── Video       cls()  tile()  text()  get()  sprite()  hide()  palette()  pattern()  scroll()  frame()  on()  off()
 └── Pad         up()  down()  left()  right()  a()  b()  start()  select()  state()
```

`n.random()` returns a number from 0 to n − 1. `Video` and `Pad` are global objects for the game console's picture chip and controller; [CONSOLE.md](CONSOLE.md) describes them.

Every class inherits these methods from `Object`:

| method | result |
|---|---|
| `toString()` | String form, the same thing `print` uses |
| `className()` | e.g. `"Number"` |
| `isA("Name")` | 1 if the object is that class or a subclass of it |
| `equals(other)` | 1 if the objects compare equal |

Operators are virtual methods of the left operand's class:

| operator | Number | String | others |
|---|---|---|---|
| `+` | addition, or concatenation if the right side isn't a Number | concatenation (the right side is converted with `toString`) | error |
| `- * / %` | arithmetic | error | error |
| `== <` … | numeric order | byte-wise order | `==` means the same object |

### Database and ResultSet

`Database` and `Object` are global class objects, so you create instances with `Database.new()`.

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
* **IMMEDIATE:** each line you type runs as its own one-line program, and errors return you to the `>` prompt. Blocks (`if`/`while`) need several lines, so use PROGRAM mode for them.

## Errors

```
?ERROR in line 3: division by zero
?ERROR in line 2: no such method 'frob'
?ERROR in line 1: database: 'item is not available'
```
