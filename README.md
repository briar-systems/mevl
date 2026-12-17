# mevl

Mach Embedded Virtual Language (mevl) is a small scripting language that runs in a virtual machine inside a [mach](https://github.com/briar-systems/mach) program.
It is typed, it compiles to bytecode, and a program reaches the outside world only through the functions its host supplies.

mevl is perfect for building a plugin/mod system on, hosting configurable business logic, and anything else you would want an embedded language for.

Performance is about on par with baseline Lua (*not* JIT Lua).

```
use std.console

def ball as {
    x:      num
    y:      num
    radius: num = 4
}

fun ball.area() num do
    ret 3.14159 * this.radius * this.radius
end

var balls: []ball = [ball{ radius: 2 }, ball{ x: 10 }]
for b in balls do
    console.print("a ball of {b.area()} at {b.x}, {b.y}")
end
```

## Build

mevl needs mach 8 and nothing else.

```sh
mach dep pull .
mach build . -p release
mach test .
```

The `mevl` command is left in `out/<target>/release/bin/`.

## Use

| Command | Does |
|---|---|
| `mevl run <file>` | runs a program, from source or compiled |
| `mevl build <file>` | compiles a program to one file a host can load or embed |
| `mevl check <file>` | reports a program's problems without running it |
| `mevl fmt <file>` | prints a file in the one layout. `-w` rewrites it, `-c` only checks |
| `mevl dump <file>` | shows the instructions a program compiles to |
| `mevl lsp` | serves an editor as a language server |

## Embed

A host compiles source to an image with `mevl.compile`, and runs the image with `mevl.vm`.

```mach
use mevl.compile;
use mevl.vm;

var made: compile.Result;
if (!compile.source(?made, ?allocator, compile.Options{level: compile.FULL}, "script/game.mevl")) { complain(made.problems); }

var script: vm.Vm;
vm.init(?script, ?allocator, vm.Options{});
vm.native(?script, "game.spawn", spawn);
if (!vm.load(?script, made.image)) { complain(vm.failure(?script)); }
compile.dnit(?made);
vm.call(?script, vm.get(?script, "game", "update"), nil, 0.016);
vm.dnit(?script);
```

[`demo/embedding/`](demo/embedding) is a whole host that compiles its script when it is built and carries it as bytes.

## Documentation

- [`doc/language.md`](doc/language.md) is the language reference.
- [`doc/embedding.md`](doc/embedding.md) covers running mevl inside a mach program.
- [`doc/tools.md`](doc/tools.md) covers the command line and the language server.
- [`doc/internals.md`](doc/internals.md) describes how it is built, for anyone changing it.

## License

mevl is licensed under the [MIT License](LICENSE).
