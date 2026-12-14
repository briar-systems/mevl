# mevl

Mach Embedded Virtual Language (mevl) is a small scripting language that runs in a virtual machine inside a [mach](https://github.com/briar-systems/mach) program. It is typed, it compiles to bytecode, and a program reaches the outside world only through the functions its host supplies.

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

A host imports one module, `mevl.vm`.

```mach
use mevl.vm;

var script: vm.Vm;
vm.init(?script, ?allocator, vm.Options{});
vm.native(?script, "game.spawn", spawn);
if (!vm.load_file(?script, "script/game.mevl")) { complain(vm.failure(?script)); }
vm.call(?script, vm.get(?script, "game", "update"), nil, 0.016);
vm.dnit(?script);
```

[`demo/embedding/`](demo/embedding) is a whole host that compiles its script when it is built and carries it as bytes.

## Documentation

- [`syntax.mevl`](syntax.mevl) is the language by example.
- [`doc/language.md`](doc/language.md) is the language reference.
- [`doc/embedding.md`](doc/embedding.md) covers running mevl inside a mach program.
- [`doc/tools.md`](doc/tools.md) covers the command line and the language server.
- [`doc/internals.md`](doc/internals.md) describes how it is built, for anyone changing it.

## Status

mevl is at 0.1.0. It is developed and tested on Linux x86_64. Linux on aarch64 and riscv64, and Windows, pass the tests under emulation. macOS builds and has not been run. The language server has been driven by scripts and random edits, and not yet used day to day in an editor.

Some long number literals read as 0, such as `18014398509481983`. That is [mach-std#1298](https://github.com/briar-systems/mach-std/issues/1298), and mevl does not work around it.

mevl is licensed under the [MIT License](LICENSE).
