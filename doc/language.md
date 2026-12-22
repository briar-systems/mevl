# The mevl language

This is the whole language.

## Text of a program

A program is UTF-8 text in files ending in `.mevl`. A statement ends at the end of its line. A line that ends in `\`, or is left open inside `(`, `[` or `{`, carries on to the next. `#` starts a comment that runs to the end of the line.

Names are letters, digits and `_`, and do not start with a digit. `lower_snake_case` is the one style. A name in `UPPER_SNAKE` can never be assigned again after it is declared.

These words are reserved:

```
and any as bool brk cnt def do end fail false for fun if in int is lock nil not
num or rec ret run str this true try use var
```

The word after a dot, and a key before a colon inside braces, is always a name and never a keyword.

| Literal | Form |
|---|---|
| number | `12`, `1.5`, `1.5e9`, `0xff`, `1_000_000`. A fraction needs a digit after the dot. A whole one is a `num` unless an `int` is wanted where it is written |
| text | `"hello {name}"`. Braces hold any expression, and a format after a `:`. Escapes are `\n` `\t` `\r` `\0` `\\` `\"` `\{` |
| raw text | `'C:\dir\{x}'`. Taken as written. `''` inside is one single quote |
| other | `true`, `false`, `nil` |

Text does not span lines.

## Grammar

```
file      = { use } { item }
use       = "use" path [ "as" name ]
path      = name { "." name }
item      = def | fun | stmt

def       = "def" name "as" ( "{" { field } "}" | type )
field     = name ":" type [ "=" expr ]
fun       = "fun" [ name "." ] name params [ type ] [ block ]
params    = "(" [ param { "," param } ] ")"
param     = name ":" type [ "=" expr ]
block     = "do" { stmt } "end"

type      = "num" | "int" | "str" | "bool" | "any" | "rec" | path
          | "[" "]" type | "@" type
          | "fun" "(" [ type { "," type } ] ")" [ type ]

stmt      = "var" name ":" type [ "=" expr ]
          | place "=" expr
          | call
          | "if" expr block { "or" expr block } [ "or" block ]
          | "for" [ name [ "," name ] "in" ] [ expr ] block
          | "ret" [ expr ]
          | "brk" | "cnt"
          | "fail" expr
          | "lock" [ expr ] block
          | "try" block
          | "run" call
place     = name | expr "." name | expr "[" expr "]"

expr      = unary { binary unary }
unary     = [ "-" | "not" ] postfix
postfix   = primary { "." name | "(" [ args ] ")" | "[" index "]" | "as" type }
index     = expr | [ expr ] ".." [ expr ]
primary   = number | text | "true" | "false" | "nil" | "this" | name
          | "(" expr ")"
          | "[" [ args ] "]"
          | [ path ] "{" [ pair { "," pair } ] "}"
          | "fun" params [ type ] block
          | "try" block
          | "run" call
pair      = name ":" expr
args      = expr { "," expr }
```

A function type's result must sit on the same line as its `)`. A function's `do` sits on the line of its `fun`. A `fun` with no block is supplied by the host. `or` on the line after the `end` of an `if` carries the `if` on. Anywhere else it is logic.

Operators, tightest first. All of them group left to right.

| Level | Operators |
|---|---|
| 1 | call, index, dot, `as` |
| 2 | `-` (one operand) |
| 3 | `*` `/` `//` `%` |
| 4 | `+` `-` |
| 5 | `..` |
| 6 | `<` `<=` `>` `>=` `is` |
| 7 | `==` `!=` |
| 8 | `not` |
| 9 | `and` |
| 10 | `or` |

## Names and files

Nothing is built in. Every name in a file is declared in that file or brought in by `use`.

- `use a.b.c` binds the name `c` to the file `a/b/c.mevl`, found beside the program's first file. `use a.b.c as d` binds `d`. Paths starting with `std` are supplied by the host.
- A name from another file is always written through its module: `console.print`, `shapes.ball`.
- A file can read and assign every top-level name of a file it uses.
- A file runs once, before the first file that uses it. Two files cannot use each other.
- A name means one thing in a file. A variable cannot share a name with a type, a function or a module. A name declared in a block hides an outer variable of that name until the block ends.
- `def` and named `fun` stand at the top level of a file only.

## Types

Every variable and parameter states its type, and the type never changes. `nil` fits every type but `int`.

A variable or a record field that is given no value starts at the default of its type: `0` for `num` and `int`, `""` for `str`, `false` for `bool`, and a new empty one for `[]T` and `rec`. The other types have no default and start as `nil`: `any`, functions, strict records, `task`, `@T` and `err`. Writing `= nil` starts a place as `nil` whatever its type but `int`, which is how a place says it may be missing.

| Type | Holds |
|---|---|
| `num` | a 64-bit float. The number type for most things |
| `int` | a 64-bit whole number, exact over its range. It is never `nil` |
| `str` | text, as bytes. It cannot be changed |
| `bool` | `true` or `false` |
| `any` | any value |
| `rec` | a plain record: any key, any value |
| `[]T` | an array of `T`. `[]any` takes any array |
| `@T` | a channel of `T`. `@any` takes any channel |
| `fun(A, B) R` | a function. The parens are always written |
| a `def` name | a strict record, or another name for a type |
| `task` | a running call |
| `err` | what `try` gives back |

A value moves into a place when the types are the same, when the place is `any`, or when the value is `nil` and the place is not an `int`. An `int` moves into a `num` place as the same number. An `any` moves into a typed place through a check that fails if it is the wrong type. `[]T` and `@T` move into `[]any` and `@any`.

- `v is T` is `true` when `v` is a `T`. It goes by name: a plain record is only a `rec`, and a strict record is only its own type. A function is a `fun(...)` type only when the whole signature matches.
- `v as T` claims that `v` is a `T`, and fails when it is not. `n as int` makes a `num` an `int`, cutting off a fraction toward zero, and fails on `nil` or a number an `int` cannot hold. `nil` passes, as it fits every type. Between types no value can share, such as `5 as str`, it is refused before the program runs.
- Inside `if v is T do ... end`, and on the right of `v is T and ...`, the variable `v` is a `T`. A variable the branch assigns to stays as it was declared.

```
fun size(v: any) num do
    if v is str do
        ret v.len
    end
    ret (v as []num).len
end
```
- Nothing turns a value into text but braces inside text.

### Numbers

`+ - * /` are float arithmetic. `//` divides and rounds down. `%` is what `//` leaves over, and takes the sign of its right side. Arithmetic on `nil` fails. Dividing by zero gives `inf` or `nan`, as floats do.

When both sides are `int`, `+ - * // %` give an `int` and wrap around past the ends of its range, and `//` or `%` by zero fails. `/` always gives a `num`. With an `int` on one side and a `num` on the other, the `int` is taken as a `num`. Nothing turns a `num` into an `int` but `as int`, so `xs.len * 0.5` is a `num`.

`==` and `<` compare an `int` and a `num` by value. Inside an `any` too, `1` and `1.0` are equal, and are one record key. `v is int` and `v is num` tell them apart.

```
var n:    int = xs.len
var half: num = n / 2
var mid:  int = half as int
```

### Text

`+` joins two texts. `<` and its kin order text by bytes. `t.len` is its length in bytes. `t[i]` is the one-byte text at position `i`, and `t[a..b]` is a copy of that span.

### Formats

A `:` after the value in braces lays it out by a format: `"{price:.2}"`, `"{name:<10}"`, `"{byte:02X}"`. The format runs to the closing brace and reads

```
[[fill] align] ["+"] ["0"] [width] ["." places] [form]
```

| Part | Takes | Does |
|---|---|---|
| `align` | any value | `<` left, `>` right, `^` centered, the odd fill to the right. Numbers sit right and anything else left when none is given |
| `fill` | any value | the character the width is padded with, a space when none is given. Any character but `{`, `}` and `"` |
| `+` | a number | shows the sign when it is not negative too |
| `0` | a number | pads with zeros between the sign and the digits. It takes no `align` |
| `width` | any value | the fewest characters the text takes. Longer text is never cut |
| `.places` | a number | digits after the point, rounded, never with an exponent. `"{2/3:.2}"` is `0.67` |
| `.places` | text | the most characters kept. `"{name:<8.8}"` is always 8 wide |
| `e` | a number | one digit, the point, `places` more and an exponent: `"{x:.3e}"` is `-3.498e13`. With no places, as few digits as read back as the same number |
| `x` `X` `b` `o` | a whole number | base 16 in lower or upper case, base 2, base 8. A negative one starts with `-`, an `int` too |

```
"{name:*^9}"     ***ada***
"{n:5}"             42
"{n:08b}"        00101010
"0x{addr:x}"     0x3f2a
"{delta:+.1}"    +0.5
```

- A format the value's type cannot take is refused before the program runs. An `any`, or a `nil`, is held to it when it comes, and fails if it does not fit.
- Width and places count characters, not bytes, so text with accents lines up.
- `nan`, `inf` and `-inf` read the same in every form, and `0` pads them with spaces.
- Width and places go up to 4096.

### Arrays

An array literal takes the type of the place it is written into. Positions count from 1 and are `int`s. Reading or writing outside `1..len` fails.

| Member | Does |
|---|---|
| `xs.len` | the number of items, an `int` |
| `xs.push(v)` | adds `v` at the end |
| `xs.pop()` | removes the last item and gives it back, or `nil` when empty. On an empty `[]int` it fails |

`a..b` is the `[]int` of the whole numbers from `a` to `b`, both ends `int`s and both included. It is empty when `a > b`. Inside brackets it is a slice, a new array holding a copy: `xs[a..b]`, `xs[..b]`, `xs[a..]`, `xs[..]`.

### Records

`{ x: 1 }` is a plain record. Any value but `nil` can be a key. `p.x` is `p["x"]`. A key that is absent reads as `nil`, and setting `nil` removes a key. A record remembers the order its keys were added in.

`def name as { ... }` declares a strict record type with exactly those fields. It is made with `name{ ... }`. A field left out starts as the default the type writes for it, or else as the default of its type. A field the type does not have is refused before the program runs.

A default is written out: a number, a text with nothing worked out inside it, `true`, `false`, a top-level name in capitals that holds a `num`, an `int`, a `str` or a `bool`, or an array or plain record of those, as `tags: []str = ["new", KIND]` is. The type holds it as data, so no code runs when a record is made, and a record a host makes starts the same way. An array or record default is a new one for each record, which is why a name that holds one is refused: every record would share it. A name in capitals is read as it stands when the record is made. Anything worked out belongs in a function that makes the record.

`def name as T` with anything else after `as` is another name for `T`.

### Functions

A function's result type follows its parameters. With none, it gives nothing back and its call cannot be used as a value. Falling off the end of a function that has a result type is refused before the program runs.

A parameter with `= value` can be left out by the caller. Those come last. An argument that arrives as `nil` takes the default. An `int` parameter with no default cannot be left out, and a call through an `any` that gives it `nil` fails.

`fun type.name(...)` declares a member of a strict type, in the file that declares the type. Inside it `this` is the record it was called on. A field and a member cannot share a name. A function kept in a plain record gets no `this`.

Functions are values and remember the variables around them. Each turn of a loop has its own loop variable.

### Any

On an `any`, a dot, an index and a call are worked out from the value when the line runs, and fail if the value cannot do it.

## Statements

- `nil` and `false` count as no. Everything else counts as yes.
- `and` and `or` give back one of their sides.
- `==` compares numbers by value and text by content. Everything else is equal only to itself.
- `if c do ... end`, then `or c do ... end` for another test, then `or do ... end` for whatever is left.
- `for x in xs` walks items. `for k, v in xs` walks keys and values, and on an array or text the key is the position. `_` takes a value that is not wanted.
- `for x in a..b` counts without building an array, and `x` is an `int`. `for cond` loops while `cond` holds. `for` alone loops until `brk`.
- `for x in ch` on a channel takes items until it is done and empty.
- A collection changed while it is walked is read at its current length.
- `brk` leaves the nearest loop. `cnt` starts its next turn. `ret` leaves the function.

A line that is only an expression must be a call.

## Failures

`fail "message"` stops the running code. `fail e` with an `err` sends the same one further up. `try do ... end` runs its lines and gives back an `err`, or `nil` when nothing failed.

```
def err as {
    message: str
    file:    str
    line:    num
    name:    str
    trace:   []err
}
```

`file`, `line` and `name` say where it failed. `trace` is the chain of callers, nearest first, each with only its place filled in. A failure nothing catches ends the task it happened in.

## Tasks

`run f(x)` starts the call as a task and gives back a `task` at once. Tasks run at the same time on every core and share everything. Two tasks changing one thing at once can lose a change. It never breaks the program.

| Member | Does |
|---|---|
| `t.wait()` | pauses until the task ends and gives back what it returned. If the task failed, the failure happens here. A stopped task gives `nil` |
| `t.stop()` | ends the task the next time it is waiting |

`lock value do ... end` lets one task at a time in for that record or array. `lock do ... end` uses the one lock the whole program shares. A lock is let go however the block is left, and a task that already holds it can take it again.

A channel hands values between tasks. A `[]` written into a channel place makes one.

| Member | Does |
|---|---|
| `ch.send(v)` | adds `v`. It never waits. `nil` cannot be sent |
| `ch.take()` | removes the oldest item, waiting if there is none. Gives `nil` once the channel is done and empty |
| `ch.done()` | says no more are coming |

A program ends when its first file has run and every task has ended. When every task is waiting and nothing can wake one, the program fails.

## The standard library

| Module | Names |
|---|---|
| `std.console` | `print(value)`, `write(value)`, `error(value)`, `read() str` |
| `std.math` | `PI`, `E`, `INF`, `floor`, `ceil`, `round`, `abs`, `sqrt`, `pow`, `exp`, `log`, `sin`, `cos`, `tan`, `atan`, `min`, `max`, `clamp`, `random` |
| `std.bits` | `band`, `bor`, `bxor`, `bnot`, `shl`, `shr`, on the 64 bits of an `int` |
| `std.parse` | `num(text) num`, giving `nil` for text that is not a number, and `int(text) any`, giving an `int` or `nil` |
| `std.text` | `find`, `starts`, `ends`, `upper`, `lower`, `trim`, `split`, `join`, `replace`, `repeat`, `byte`, `char` |
| `std.list` | `sort`, `insert`, `remove`, `find`, `reverse` |
| `std.time` | `now() num`, `clock() num`, `sleep(seconds)` |
| `std.file` | `read(path) str`, `write(path, text)` |

The host decides which of these a program may use.

## Fine print

The rules above leave some corners open. This is how each one is settled.

### Text of a program

- There is no binary literal. Numbers are decimal or `0x`.
- There is no `+=` or any other assignment but `=`.
- A function can be named by a keyword, as `parse.num` and `parse.int` are. It is then reached only through its file.
- A key in a record literal is a name. Any other key is set with `r[key] = value`.

### Types and values

- An array literal written where no array type is expected is a `[]any`.
- `==` between two different types, neither of them `any`, is refused before the program runs.
- `<` and its kin on `nil` fail.
- A slice clamps its ends to the array, so it never fails.
- A whole number written past what an `int` holds is a `num`, and is refused where an `int` is wanted. `-9223372036854775808` is the least `int`.
- `0x` with 16 digits writes all 64 bits of an `int`, so `0xFFFF_FFFF_FFFF_FFFF` is `-1`.
- A range longer than 100 million items fails.
- Text shown inside an array or a record is quoted. On its own it is not.
- A key that is removed and set again keeps the place it first had.
- One loop name over a record walks its values.
- Reading a field through an `any` fails when the value is a strict record with no such field.
- A top-level variable read by a function before the line that declares it has run is `nil`, whatever its type and even when it is given no value. Its default is put there by that line.
- An `err` the vm makes starts as any other does: `message` is `""` and `trace` is `[]` on each entry of a trace.
- A channel field starts as `nil`, and `[]` is not taken as a default for one. Make the channel where the record is made.

### Statements

- `run` takes a call of a function and nothing else.
- `lock` on a value that is not a record or an array fails.
- `fail` takes text or an `err`. Any other value that reaches it through an `any` fails with the text that value shows as.
- A trace holds at most 32 callers.

### Tasks

- A failed task that something waits on fails the waiter, and is reported nowhere else.
- A failed task nothing waits on is reported on the host's error output. That happens when the host's call into the program ends, or when the task can no longer be reached, whichever comes first.

### Limits

| What | At most |
|---|---|
| fields in one `def` | 256 |
| parameters of one function | 64 |
| values one function holds at once, its variables included | 256 |

### The standard library

- `math.round` rounds a half away from zero.
- `math.pow` is exact for whole powers up to 1024, and within about 1e-13 of the true value otherwise. `sin`, `cos` and `tan` are within about 1e-13.
- `text.upper` and `text.lower` change ASCII letters only.
- `text.find` gives `0` when the text is not found or its starting place is outside the text. `list.find` gives `0` when no item is equal. A position is never `0`, and an `int` is never `nil`. Kept in a `num`, the result is still never `nil`, so code from before 0.9.0 that tests `at == nil` must test `at == 0`.
- `text.split` with an empty separator gives each byte. `text.replace` with an empty text to look for changes nothing.
- `text.byte` outside the text fails. `text.char` takes a whole number from 0 to 255.
- `std.bits` works on the 64 bits of an `int` in two's complement. `shr` fills from the left with 0. A shift of 64 or more gives 0, and one below 0 fails.
- `parse.num` reads what a number literal allows, with a sign before it and spaces around it. `parse.int` reads a whole one an `int` can hold the same way.
