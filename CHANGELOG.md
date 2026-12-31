# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.12.4] - 2026-12-31

### Changed

- The optimizer converts a `num` position to an `int` once in `counts[slot] = counts[slot] + 1` and other repeated uses of an unchanged position (#101).
- `text.find`, `text.split` and `text.replace` look for a part many bytes at a time. Finding a rare word in 1 MB takes 0.03 ms instead of 2.4 ms (#119).
- `text.replace` gives back the same text when there is nothing to replace, and `text.repeat` no longer copies everything again for each repetition (#119).

## [0.12.3] - 2026-12-30

### Fixed

- A native that makes a large array in one call no longer leaves the collector further behind with each call (#116). When a full collection is under way, one `vm.collect` between calls now frees what the host has let go of since it began.

## [0.12.2] - 2026-12-27

### Fixed

- `mevl lsp` checks the open files again when the editor says that files changed on disk (#114). A script kept the problems it had when a module it uses changed without being open.

## [0.12.1] - 2026-12-26

### Fixed

- A thread that has run a vm no longer keeps pointing at it (#110). A host with several vms could read freed memory after it closed one. A native that ran a vm of its own left its thread without its own worker, so with several threads two could allocate from one worker's memory.

## [0.12.0] - 2026-12-26

### Added

- A host can run a call a turn at a time (#111). `vm.pause` sets how long a `load`, `call` or `drain` may run before it gives back with its tasks where they are. `vm.paused` says whether it did, `vm.resume` goes on with it, `vm.stop` ends it, and `vm.asleep` says how long until there is something to go on with.

## [0.11.1] - 2026-12-25

### Fixed

- An `int` variable written as a field of a plain record literal, as `{ id: id }`, is stored as itself. It stored whatever value shared its register (#104). An image built by an earlier mevl keeps the wrong code, so build it again.
- A condition such as `if x == 0` holds when `x` is an `any` with that `int` in it. It was always false there, and `!=` always true, though the same comparison as a value was right (#106).
- Storing in a record under a key written in the program, when the record has to grow, no longer reads memory past the task's registers. In a program with many texts it could end the host with a segfault (#108).

## [0.11.0] - 2026-12-23

### Changed

- mevl builds on mach 8.24.0 and mach-std 11. A host must build with std 11 as well, since the vm and the compiler take std's `Allocator`, whose `fn_deallocate` now returns `err[Error]` and which has a new `fn_zallocate`. mach 8.24.0 fixes wrong code in optimized builds, so rebuild anything built with an earlier mevl.

## [0.10.0] - 2026-12-22

### Changed

- `int` arithmetic and tests against a constant take it as an operand, as those on `num` do, instead of loading it first. Typed `int` code runs no more bytecode than the same code on `num`. A loop of int arithmetic runs about 30% fewer cycles than before, and fewer than the same loop on `num` (#96).
- mevl needs mach 8.20.4 or later to build. Its vm loop gets a dispatch jump at the end of each instruction, so the processor predicts what follows each instruction separately. With no change to mevl's source, recursive calls run about 30% fewer cycles and loops 10 to 40% fewer (#98).
- An image is version 7. An image built by an earlier mevl is refused, and must be built again (#96).

## [0.9.0] - 2026-12-21

### Added

- `if v is T do` treats `v` as a `T` inside its branch, and `v is T and ...` does on the right of the `and`, so the test needs no `as` after it. A local of the function is read with no further check. A global, or a variable an inner function can change, is checked again where it is read. A variable the branch assigns to is not narrowed (#87).
- `int`, a 64-bit whole number that is exact over its range and never `nil`, starting at `0`. Its arithmetic wraps, `//` and `%` by zero fail, and `/` gives a `num`. An `int` widens to a `num` where one is wanted, and a `num` becomes an `int` only by `as int`. Inside an `any`, `1` and `1.0` are equal and one record key, and `is int` and `is num` tell them apart (#48).
- `[]int` holds its items raw, and an `int` field, variable or parameter is never boxed. Formats lay an `int` out from its exact digits (#48).
- `parse.int(text)` gives the `int` a text spells, or `nil` (#48).
- A host makes and reads ints with `vm.int`, `vm.is_int` and `vm.as_int`, and a native takes one with `native.arg_int` (#48).

### Changed

- `v as T` claims that `v` is a `T` and fails when it is not, as moving an `any` into a typed place does. Before, it gave `nil`. A test that may fail is written with `is`. `as` between types no value can share, such as `5 as str`, is refused before the program runs (#87).
- An image is version 6. An image built by an earlier mevl is refused, and must be built again (#87, #48).
- `int` is a keyword (#48).
- `.len`, positions and ranges are `int`s. `a..b` is a `[]int`, so `var r: []num = 1..10` is refused, and a `num` used as a position is written `n as int` (#48).
- `std.bits` works on the 64 bits of an `int` in two's complement, so `bits.bnot(0)` is `-1`. A shift of 64 or more gives 0 (#48).
- `text.find` and `list.find` give `0` instead of `nil` when nothing is found. A test of their result against `nil` still compiles when the result is kept in a `num` or an `any`, and is never true, so it must become a test against `0`. `text.find`, `text.byte`, `text.char`, `text.repeat`, `list.insert` and `list.remove` take and give `int`s (#48).
- An integer field of a host's mach record is an `int` in the program, and `vm.into` takes an `int` or a whole `num` for one (#48).
- `vm.item` takes the vm first, for an item of a `[]int` too wide to sit in a value (#48).

### Fixed

- `vm.call` passes an integer as an `int`, so a host can call a function that takes one. Before, it passed a `num`, which an `int` parameter refuses (#92).
- A failure names a type that starts with a vowel with `an`, as in "an int is needed here, and this is a num", and a check names `nil` with no article (#48).
- `x = f(x)`, where `x` is the variable a function declared last, no longer overwrites `x` with `f` before the call reads it (#89).

## [0.8.0] - 2026-12-20

### Added

- A compile whose allocator refuses it memory fails, and the host goes on. `compile.source` and `compile.text` give 0, set the new `Result.out_of_memory`, and say in `problems` that compiling ran out of memory. `dnit` gives everything back. Before, the process ended (#80).

### Changed

- Nothing in mevl assumes an allocation succeeds. The CLI says it ran out of memory and exits with 70, and the language server refuses a request it has no memory to answer with an error, and sends each message whole or not at all. Before, each of them ended the process (#80).

## [0.7.0] - 2026-12-17

### Added

- A vm whose allocator refuses it memory ends, and the host goes on. The call under way gives 0, every task in the vm ends, and no `try` takes it in. `failure` says the vm ran out of memory, and from then on `load`, `check`, `call` and `drain` give 0 with the same failure, `collect` does nothing, and the value helpers give nil. `dnit` gives everything back. Before, the process ended (#50).

### Changed

- Compiling and running are apart. `mevl.compile` makes an image from source with its own allocator: `compile.source(result, allocator, options, name)` reads the first file from disk, `compile.text(result, allocator, options, name, text)` takes it from the host, and `compile.dnit(result)` lets it go. `result.problems` says what is wrong when it gives 0. `Options` carries `find`, `ctx` and `level`. `mevl.image.Image{data, len}` is the program's bytes, and `mevl.vm` runs one and takes no source (#81).
- `vm.load(vm, image)` takes an `Image` where it took a `View`, and copies it, so the bytes are the host's again once it gives back. `vm.check(vm, image)` checks one without running it (#81).
- An image is version 4. A constant is exported as one, so `vm.set` refuses it by what the image says rather than by how its name is spelled. An image built by an earlier mevl is refused, and must be built again (#81).

### Removed

- `vm.load_source` and `vm.load_text`. Compile with `compile.source` or `compile.text` and pass `result.image` to `vm.load` (#81).
- `vm.load_image`. Reading an image from a file is the host's, which then passes the bytes to `vm.load` (#81).
- `vm.check_source` and `vm.check_text`. Compile, then `vm.check` (#81).
- `vm.Options.find` and `vm.Finder`. A host that serves files gives `find` and `ctx` in `compile.Options`, and `compile.Finder` is its type (#81).

## [0.6.0] - 2026-12-17

### Added

- A host can check that a program would load without running any of it. `vm.check_source` and `vm.check_text` compile it as `load_source` and `load_text` do, join its natives to the vm's, natives taken away with `forbid` included, and let it go, so the vm can still load. When it would not load, `failure` says why in the words the load would (#77).

## [0.5.0] - 2026-12-17

### Added

- A format after a `:` in interpolation braces lays the value out: `"{price:.2}"`, `"{name:<10}"`, `"{byte:02X}"`, `"{x:.3e}"`. It reads `[[fill]align][+][0][width][.places][e x X b o]`: a fill character and alignment, a sign, zero padding, a width, places after the point or the most characters of text, and an exponent or base 16, 2 or 8 for a number. Width and places count characters. A format the value's type cannot take is refused before the program runs, and an `any` is held to it when it comes (#74).

### Changed

- An image is version 3, for the instruction that lays a value out. An image built by an earlier mevl is refused, and must be built again (#74).

## [0.4.0] - 2026-12-17

0.3.4 was tagged but never published: its release build crashed on macOS at every thread exit, in std (briar-systems/mach-std#1329). 0.4.0 carries everything listed under 0.3.4, on std 10.19.0, which fixes it.

### Added

- A host can make an array of any item type the program names. `vm.type(vm, file, name)` finds a type by how source writes it (`str`, `[]num`, `@str`, `player`, `[]player`), and `vm.array_of(vm, type)` makes an empty array of it, which a program binds as that type. `vm.array` still makes a `[]any`, which a program's `[]str` refuses (#71).
- `mevl.vm` has checked helpers for a native's values. `arg_num`, `arg_bool`, `arg_text` and `arg_whole` fail the call on `nil` or a value of another kind, `arg_num_or`, `arg_bool_or`, `arg_text_or` and `arg_whole_or` give a default for `nil` or a value left out, and `arg_some` fails on `nil` alone. A failure names the value and what it is (#49).

### Changed

- `mevl.vm.native`'s `num`, `text` and `whole` are renamed `arg_num`, `arg_text` and `arg_whole` (#49).
- A big array or record that was stored into since the last collection is traced only where it changed, in parts of 64 values, so a minor collection with a large old table in it stops the program for 0.01 ms where it took 0.4 ms (#64).
- std is 10.19.0.

## [0.3.4] - 2026-12-16

### Changed

- A full collection marks in stops of about 1 ms each, with the tasks running between, where it stopped the program 31 ms at 100 MB live and 305 ms at 1 GB. While it marks, new objects are made marked, a store over a value logs the value it overwrites, and a task is scanned once before it next runs. A host's `collect` still finishes in one stop (#54).

### Fixed

- After a full collection that found a lot of garbage, one thread gave every empty chunk back to the allocator at once while every task waited, up to 300 ms at 1.5 GB live. A heap now keeps the room it hands out before the next full collection, and gives the rest back four chunks at a time as threads take cells. A host's `collect` gives it all back at once (#65).

## [0.3.3] - 2026-12-16

### Changed

- Most collections are minor: they trace only what was made since the last one, from the roots and from the old objects a young one was stored into, and sweep only the chunks that handed out cells since. A minor collection stops the program for a few microseconds whatever is live, where every collection took 3.5 ms at 10 MB, 35 ms at 100 MB and 350 ms at 1 GB. A full collection runs once what lived through minor ones adds up to what the last full one found live, and still marks everything (#57).
- The option `floor` is how many bytes a vm hands out between one collection and the next. `collect` is always full (#57).
- Sweeping is lazy, a chunk at a time as threads take cells, so the stop that ends a collection no longer sweeps (#53).
- Every store into a heap object goes through a store barrier, which costs a loop of nothing but stores up to 8% (#56).
- A collection stops every worker sooner: a task stops at its next loop turn or call, and stopped workers wake each other once. The mean wait for sixteen tasks to stop is 0.044 ms, where it was 0.25 ms (#60).

## [0.3.2] - 2026-12-16

### Added

- `bench/pauses` measures how long a collection stops the program, at a chosen live size on one task or one for each core. The heap counts its collections, their total and longest time, and apart from that the time spent waiting for every task to stop (#3, #46).

### Fixed

- A collection with a task on every core stops the program about half as long as before. At 100 MB live on sixteen cores of a Ryzen 7 5800X3D the mean is 43 ms where it was 93, and at 10 MB it is 4 ms where it was 8. A collection clears each task's stack only up to the highest register the task has used since the last one (#46).

## [0.3.1] - 2026-12-14

### Fixed

- A host call is about 80 ns, with one thread or with one on every core. It was 230 ns with one thread, and 19 us with one on each of sixteen cores, since every call woke every thread of the vm (#2).
- A host call hands the tasks an earlier one left asleep to one of the vm's threads to wake on time. Before, only a thread that happened to be timing them already did (#2).
- An empty array is one allocation, and its items are allocated on the first push. A record with an array field it leaves empty is made in 68 ns where it took 80 (#1).
- The language server knows a file by one spelling of its name, so a file in a `--use` folder is the one the editor has open when the two were written differently: a drive letter in another case, or a folder given as `./decl` (#39).

## [0.3.0] - 2026-12-14

### Added

- A file of `-` is the program on stdin, for every command that takes a file. `mevl fmt -` lays out text that is in no file, as an editor needs (#34).
- `--use <dir>` names a folder use paths are also looked up in, for scripts that use files their host serves. It goes with any command, `mevl lsp` among them, and can be given more than once (#35).

### Changed

- For a host that calls the compiler itself: `build.file` and `build.text` of `mevl.build` take a `build.Files`, which says where a program's files are found, in place of an allocator and a resolver.

### Fixed

- `mevl run` ends the line of the message when a program does not load.
- A `do` on the line after its `fun` is one problem, reported at the `do`, where it was three that did not say what was wrong (#32).

## [0.2.0] - 2026-12-14

### Added

- A host can end a call that runs too long. `Options.limit` and `vm.limit` set how many seconds a `load`, `call` or `drain` may run, and `vm.interrupt` cuts off the one under way from any thread. The call gives 0 with a failure that says it was cut off (#12).
- A host can hold source itself. `Options.find` is asked for each file a program uses, and `vm.load_text` compiles text in memory without reading the disk (#16).
- A host can read a record whose keys it does not know. `vm.next` steps through a plain record's keys and values, and a strict record's fields (#17).
- A host can say when a vm collects. `Options.floor` sets how many bytes it hands out before a collection is due, where it was always 4 MB, and `vm.collect` runs one between calls (#18).

### Changed

- **Breaking.** A native member is known to the host by its file, its type and its name: `fun ball.push(...)` in `game.mevl` is `game.ball.push`, where it was `game.push` and shared that name with a function `push` beside it. A host that supplies a native member renames it. Two natives that would still share a name are reported as a problem (#15).
- `vm.drop` takes the same time however many values are held, where it searched them all: 18 ns with 10 000 held, from over 1 microsecond. `vm.at` and `vm.put` no longer make a text for the key on each call: `at` takes 34 ns from 110, and a million of them hand out nothing where they handed out 30 MB (#19).
- Images are version 2. One compiled by 0.1 is refused and must be built again.
- `vm.drain` clears the last failure before it runs, as `vm.call` does.

### Fixed

- `vm.hold` and `vm.drop` are safe from natives running on several threads at once (#19).
- A program needs only the natives its code names. Taking one native away with `vm.forbid` used to stop every program that used its module from loading (#14).

## [0.1.1] - 2026-12-14

### Fixed

- A native, or the `out` or `err` of a vm's options, that calls back into its own vm is refused with a failure that says so. It used to hang the host (#13).

### Changed

- `doc/embedding.md` says what `time.sleep` does to `call` and `drain` (#20).

### Removed

- `syntax.mevl`, a working sketch that was not meant to ship.

## [0.1.0] - 2026-12-14

The first version.

### Added

- The language, as `doc/language.md` describes it: typed variables that start at the default of their type, `num`, `str`, `bool`, `any`, plain and strict records with field defaults held as data, typed arrays, functions as values, members of strict types, `try` and `fail` with an `err` that carries a trace, tasks with `run`, channels and `lock`, and files joined by `use`.
- A compiler from source to bytecode, and a vm with a stop-the-world collector that runs tasks on every core.
- An optimizer driven by a table of passes: constant folding and propagation, removal of code that cannot run, inlining of small functions with the failure trace kept exact, jump threading, and a sweep of unreached instructions.
- Images: a whole program compiled to one `.mevlc` file, loaded from disk or embedded in a host and run in place.
- The host module `mevl.vm`: a vm, natives supplied by name, `load` and `load_image` for a compiled program and `load_source` for source, values, records carried across with `from` and `into`, calls into a program, and sandboxing by what the host supplies.
- The standard library: `console`, `math`, `bits`, `parse`, `text`, `list`, `time` and `file`.
- The `mevl` command: `run`, `build`, `check`, `fmt`, `dump`, `lsp` and `version`.
- A formatter with one layout and no options.
- A language server: problems as you type, formatting, hover, definition, references, rename, an outline and completion.
- `demo/embedding/`, a host that compiles its script when it is built and embeds the image.
