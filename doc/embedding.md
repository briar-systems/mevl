# Embedding mevl

A host is a mach program that runs mevl inside itself. It works through three modules, each a step it can take alone and combine as it likes:

| Module | Does |
|---|---|
| `mevl.image` | the `Image`: the bytes of a compiled program. Where they come from or go, a file, the network or the host's own memory, is the host's to say |
| `mevl.compile` | turns source into an `Image` |
| `mevl.vm` | runs an `Image`, and cares not where it came from |

`demo/embedding/` is a whole host built this way, and `src/test/host.mach` exercises every call.

## The shape of a host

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

Add mevl to a project as a dependency, and the modules are there:

```toml
[dep.mevl]
git = "https://github.com/briar-systems/mevl"
version = "^0.11.0"
```

## The vm

| Call | Does |
|---|---|
| `init(vm, allocator, options)` | makes a vm, with every `std` native in place |
| `dnit(vm)` | ends it and gives back all it took |
| `native(vm, name, f)` | supplies the function behind a native, before `load` |
| `forbid(vm, prefix)` | takes away every native whose name starts with the prefix |
| `load(vm, image)` | takes a copy of an image and runs the top-level code of its files |
| `check(vm, image)` | whether `load` would take the image, running none of it |
| `failure(vm)` | why the last `load`, `call` or `set` did not go through, as text |
| `thrown(vm)` | the `err` record a failed call threw, or `nil` |
| `limit(vm, seconds)` | sets how long a `load`, `call` or `drain` may run from now on |
| `interrupt(vm)` | cuts off the one under way, from any thread |
| `pause(vm, seconds)` | sets how long a `load`, `call` or `drain` may run before it gives back to go on later |
| `paused(vm)` | whether the last one did |
| `resume(vm, out)` | goes on with it for one more turn |
| `stop(vm)` | ends it instead |
| `asleep(vm)` | how many seconds until there is something to go on with. 0 when there is now, -1 when there is nothing |
| `collect(vm)` | frees what nothing reaches, for a host between calls |

`Options` has seven fields, and all of them can be left out.

| Field | Means |
|---|---|
| `threads` | how many threads run tasks, the host's own included. 0 is one for each processor |
| `out`, `err` | where console output and problems go. Left out, they go to the process's own |
| `ctx` | the host's own pointer. `out` and `err` are given it, and a native reads it with `host(c)` |
| `careful` | 1 runs every instruction the long way, to test the vm against itself |
| `limit` | how many seconds a `load`, `call` or `drain` may run before it is cut off. 0 is no limit |
| `floor` | how many bytes the vm hands out between one collection and the next. 0 is 4 MB |

The rules a host keeps:

- A vm stays where it is in memory once made.
- One host thread uses a vm at a time. `interrupt` is the one call another thread may make.
- A vm holds one program. A second `load` is refused.
- `load` keeps a copy of the image, so the host's bytes are its own again once `load` gives back.

## Memory

A vm takes every byte it uses from the allocator `init` is given, and `dnit` gives all of it back. Any allocator will do, and the vm puts a lock around it, so it need not be safe for threads.

That includes an allocator that never frees, such as `std.allocator.fixed` over a buffer. For a script that runs once and is thrown away, give the vm one, and reset it after `dnit`:

```mach
var state: fixed.FixedState;
var bump:  A.Allocator;
fixed.make(?bump, ?state, buffer, size);

vm.init(?script, ?bump, vm.Options{threads: 1});
vm.load(?script, image);
vm.call(?script, vm.get(?script, "job", "run"), ?out);
vm.dnit(?script);
fixed.reset(?state);
```

The collector still runs in such a vm, and what it frees is used again by the vm, so only what the vm asks the allocator for counts against the buffer.

### When the allocator runs out

The first time the allocator refuses the vm anything, the vm has run out of memory and is done. The call under way gives 0, every task in the vm ends as it does when a call is cut off, and no `try` in the program takes it in, since a program has nothing it could do about it. `failure` says the vm ran out of memory. The host goes on as before.

```mach
if (!vm.call(?script, update, nil, dt)) { complain(vm.failure(?script)); }
```

A vm in that state does nothing more. `load`, `check`, `call` and `drain` give 0 with the same failure, and `collect` does nothing. The helpers that make values, `str`, `record`, `array` and the like, give nil, and `put` and `push` fail. `dnit` still gives everything back, so a host that keeps many vms drops the one that ran out and makes another. The same holds when the allocator refuses `init` or `load`.

### When the vm collects

A vm collects each time it has handed out `floor` bytes, 4 MB unless the options say otherwise. Most of those collections are minor: they look only at what was made since the last one, and take microseconds however much is live. Once what lived through them adds up to what the last full collection found in use, the next one is full and looks at everything, so a vm holds at most about twice what it uses, plus its floor. `collect` is always full. One vm that runs a game does well with that. A host with many small vms sets the floor low, since each may hold up to its floor in garbage: a vm that makes garbage steadily holds near 600 KB with `floor: 262144` and over 4 MB without.

```mach
vm.init(?script, ?allocator, vm.Options{floor: 262144});
```

A collection runs only inside `load`, `call` and `drain`. What a host makes between calls with `record`, `array`, `str` and `push` waits for the next one, and so does the garbage of a vm that is seldom called. `collect(vm)` runs one now. A host calls it when it has a moment, and everything it made and does not hold is gone after it. Inside a native it does nothing, since a vm that is running collects by itself.

A collection stops every task while it runs, for about 0.6 ms for each MB the program keeps live, measured in [internals](internals.md#heap). A program that keeps 10 MB live stops for about 5 ms now and then. A host with a frame to keep calls `collect` where it has the time to spare.

Making a vm, loading an embedded image, calling a small function and dropping the vm takes about 6 microseconds with `threads: 1`. A bump allocator takes a fifth off that. It makes no difference to a script that runs for long, since the vm asks for memory in 64 KB pieces and hands out objects from those itself.

## When the vm runs

Tasks run only inside `load`, `call` and `drain`, on the calling thread and on the vm's own. When one of those returns, nothing in the vm is moving, so the host reads and changes values freely. With `threads: 1` there is only the caller's thread.

A `call` of a function that does nothing takes about 80 ns, with one thread or with one on every core. The vm's own threads sleep while there is nothing for them, and a call wakes one only when the program starts a task. A host can call into the program once for each thing it updates, though a loop inside the program over all of them costs less again.

A vm that is running cannot be entered again. A native, or the `out` or `err` of the options, that calls `call` on its own vm gets 0 with a failure that says so, and `drain` there does nothing. A native that is handed a function to call keeps it with `hold`, and the host calls it once its own call has returned.

A task that sleeps holds up whoever waits for it. `call` on a function that calls `time.sleep` takes as long as the sleep, and `drain` gives back only when no task is asleep, so it never does while one sleeps in a loop. A host that cannot wait sets a limit, takes `std.time.sleep` away with `forbid`, or supplies its own native under that name. One that gives turns, as below, is never held up.

## Compiling

`mevl.compile` turns source into an image. One call compiles one program, and its `Result` holds the image and the problems until `dnit` gives back all the compile took.

| Call | Does |
|---|---|
| `source(result, allocator, options, name)` | compiles the program whose first file is `name` on disk |
| `text(result, allocator, options, name, text)` | compiles one whose first file is text the host holds, and reads no disk |
| `dnit(result)` | gives back the image, the problems and all else the compile took |

Each gives 1 when `result.image` holds the program, and 0 when `result.problems` says why not: the program's mistakes, a file that cannot be read, or compiled bytes where source belongs. A `Result` stays where it is in memory until `dnit`. The allocator is the compile's own, and may be the vm's or another.

When that allocator refuses the compile anything, the compile gives 0 and sets `result.out_of_memory`, and `result.problems` says only that compiling ran out of memory. The host goes on, and `dnit` gives back what the compile took, as it does after any other compile.

| Field of `Options` | Means |
|---|---|
| `level` | how much the optimizer does: `compile.NONE`, `compile.FULL`, or a level between |
| `find` | the host's own files, asked for each file the program uses |
| `ctx` | the host's own pointer, which `find` is given |

A host can hold source itself: a library it carries inside it, or text it was handed from an archive or over a wire.

```mach
fun find(ctx: ptr, path: View, text: *View) u1 {
    if (!view.is(path, "game.api")) { ret 0; }
    @text = View{data: ?API[0], len: $length_of(API)};
    ret 1;
}

compile.text(?made, ?allocator, compile.Options{level: compile.FULL, find: find}, "mods.intro", source);
```

`find` is asked for each file a program uses, by the path its `use` wrote, after `std` and before anything else. It sets the text and gives 1, or gives 0. The text must last until the compile gives back, and a mistake in it is reported under the path as a file's name, `game/api.mevl`.

`text` takes `name` as the use path the text goes by, and a vm's `get` finds the program's top-level names under it. It never reads the disk, so its program reaches `std`, what `find` gives it, and nothing else. `source` asks `find` too, and then looks beside the program's first file.

## A program that does not stop

A program can loop for ever, and a host that calls it would wait for ever. Two things end such a call.

```mach
vm.init(?script, ?allocator, vm.Options{limit: 0.05});
if (!vm.call(?script, update, nil, dt)) { complain(vm.failure(?script)); }
```

A `load`, `call` or `drain` that runs past the limit is cut off. `limit(vm, seconds)` changes the limit between calls, so a host can give `load` longer than a call it makes every frame. `interrupt(vm)` cuts off the one under way at once, and is safe to call from another thread, such as one that watches the clock for a host with no limit set.

Either way `call` gives 0 and `failure` says the call was cut off and why. The cut ends every task that is running, ready to run or asleep, not only the one the host called. Their `lock` blocks are let go, and no `try` takes the cut in. A task that waits on a channel, a lock or another task stays as it is. The program's values stay too, and the vm takes calls as before.

A running task looks at the clock every few thousand loop turns and calls, and the limit runs from the first look. A call too short to get that far never reads the clock, so a limit costs it nothing, and a long one is cut off a little after the limit and not on it. A `load` has one limit for all of its files. A native that waits on the outside world is not looked in on, so a call is cut off only once such a native has given back. A function that had already run to its end when the cut came gives its answer as usual.

## A program that takes its time

A host with a screen to draw may want a long call to go on without waiting for it. `pause` sets how long a turn is, and a `load`, `call` or `drain` not done by then gives back with every task where it is.

```mach
vm.pause(?script, 0.004);
var done: u1 = vm.call(?script, job, ?out);
for (!done && vm.paused(?script)) {
    draw();
    done = vm.resume(?script, ?out);
}
if (!done) { complain(vm.failure(?script)); }
```

It gives 0 then, as a call that failed does, and `paused` tells the two apart. `resume` runs one more turn, and gives 1 and the result once the call has ended. `stop` ends it for good, as `interrupt` ends one under way.

Between turns nothing in the vm is moving, so the host reads and changes values, holds them and collects as between any two calls. The program goes on where it was and is told nothing, so what the host changes is changed under it. A vm with a `load` or `call` paused takes no other `call`, `load` or `drain` until that one has ended. A paused `drain` gives way to a `call`, since the tasks it ran are only left behind again.

A turn is measured as a limit is, so it runs a little over, and a native is not looked in on. A turn in which every task sleeps ends at once, and `asleep` says when to come back. A `limit` counts each turn alone, so one longer than a turn never cuts anything off.

## Sandboxing

A program reaches the outside world only through natives, and every native has a name. A host decides what a program may do by what it supplies.

```mach
vm.forbid(?script, "std.file");
vm.forbid(?script, "std.console.read");
```

A program that names a native the host has not supplied does not load, and `failure` names the first one that is missing. Nothing of it runs. Only the natives its code names count: a program that says `use std.console` and prints loads without `console.read`. A native it declares and never names may be missing, and so may the rest of a module it uses a part of. The host can still reach such a function with `get`, and calling it fails.

That holds for an image the host compiled from source. An image from anywhere else is trusted, so compile what the host did not write, and never load bytes it was handed as an image. [Shipping a compiled program](#shipping-a-compiled-program) has the rest.

`check` tells a host whether `load` would take an image, without running any of it. It joins the image's natives to the vm's and lets the image go, so the vm can still load afterwards. It gives 1 when a load would get as far as the program's top-level code, and otherwise `failure` says why in the words `load` would use. A host that vets programs it does not trust, such as an index of mods, compiles each and checks the image against a vm set up as the real one would be, natives taken away included.

## Natives

A file declares a function with no body, and the host supplies it under the file's path and the function's name.

```
# script/game.mevl
fun spawn(kind: str, x: num, y: num) num
```

```mach
fun spawn(c: *vm.Call) vm.Value {
    val game: *Game = vm.host(c);
    val kind: View  = vm.arg_text(c, 0);
    val x:    f64   = vm.arg_num(c, 1);
    val y:    f64   = vm.arg_num_or(c, 2, 0.0);
    if (c.failed) { ret vm.NIL; }
    place(game, kind, x, y);
    game.spawned = game.spawned + 1.0;
    ret vm.num(game.spawned);
}

var game: Game;
vm.init(?script, ?allocator, vm.Options{ctx: ?game});
vm.native(?script, "game.spawn", spawn);
```

| Call | Does |
|---|---|
| `arg(c, i)` | value `i` the call was given, counted from 0 |
| `arg_num(c, i)`, `arg_bool(c, i)`, `arg_text(c, i)` | value `i` as a number, a `u1` or the bytes of a text. Fails the call when it is `nil` or something else |
| `arg_int(c, i)` | value `i` as an `i64`. Fails the call when it is not an `int` |
| `arg_whole(c, i, most)` | value `i` as a whole number from 0 to `most`, an `int` or a whole `num`, and fails the call when it is not one |
| `arg_num_or(c, i, none)`, `arg_bool_or`, `arg_text_or`, `arg_whole_or(c, i, most, none)` | the same, but `none` when value `i` is `nil` or was left out |
| `arg_some(c, i)` | value `i`, and fails the call when it is `nil` |
| `host(c)` | the `ctx` of the vm's options |
| `fail(c, why)` | fails the call as `fail` does in a program. Gives `nil` to return in turn |
| `leave(c)`, `enter(c)` | steps out of the vm around a wait on the outside world, and back in |

A member can be a native too. Its type's name stands between the file's path and its own, so a member and a function of one name are two natives:

```
# script/game.mevl
fun ball.push(dx: num, dy: num)
fun push(what: str)
```

```mach
vm.native(?script, "game.ball.push", push_ball);
vm.native(?script, "game.push", push);
```

A member is given the record it was called on as value 0, and the values of the call after it. A program that declares a native member needs it whether or not its code names it, since a member can be reached through an `any`. Two natives the host would know by one name are a problem in the program, which a type `ball` in `game.mevl` and a file `game/ball.mevl` can come to.

A helper that fails the call gives back 0, an empty view or `nil`, and sets `c.failed`. A native that read its values this way checks `c.failed` once before it acts, and gives back `nil`. The failure names the value and what it had to be, as in `value 2 of this call must be a number, and it is nil`.

`as_num` and `as_bool` give 0 for `nil`, so a native that reads its values with them cannot tell `set_volume(nil, 0)` from `set_volume(0, 0)`. Reading with `arg_num` or `arg_num_or` says which `nil` means: a failure or a default.

What a native can rely on:

- Each value is of the type the declaration gives it, or `nil`. A default in the declaration has already been filled in.
- What it gives back is checked against the declared result type, and a wrong one fails the call.
- `c.vm` is the vm, for making values.

Some conventions keep natives alike:

- An id of 64 bits is an `int`, which holds every one exactly. A `num` is whole only to 2^53, so an id never goes through one.
- A position in a text counts bytes from 1, as indexing a `str` does in a program, and is an `int`.
- A native whose value may be left out says so with a default in its declaration, or reads it with an `_or` helper. Either way `nil` never quietly stands for 0.

A native that will block, on a file or a socket or a sleep, calls `leave` first and `enter` after, and touches no value between the two. The vm's other tasks carry on meanwhile. With more than one thread a native can run on any of them.

## Values

A `vm.Value` is a value of the program as the host holds it. It is a type of its own, made and read only through these.

| Make | Read |
|---|---|
| `NIL` | `is_nil(v)` |
| `num(n)` | `is_num(v)`, `as_num(v)` |
| `int(vm, n)` | `is_int(v)`, `as_int(v)` |
| `bool(b)` | `is_bool(v)`, `as_bool(v)` |
| `str(vm, view)` | `is_str(v)`, `as_str(v)` |
| `record(vm)` | `is_record(v)`, `at(vm, v, key)`, `put(vm, v, key, value)`, `next(vm, v, place, key, value)` |
| `array(vm)` | `is_array(v)`, `len(v)`, `item(vm, v, i)`, `push(vm, v, value)` |
| `array_of(vm, type(vm, file, name))` | an array of the items a type of the program names |
| `make(vm, file, name)` | a strict record of a type the program declares, as `name{}` makes it |
| | `is_fun(v)`, `equal(a, b)` |

- `as_num` of a value that is not a `num` is 0, and `as_str` of one that is not text is empty. Ask first when it matters.
- `is_num` is false for an `int`, as `is num` is in a program. `as_int` of a value that is not an `int` is 0.
- `int` gives `nil` when the vm has run out of memory, which only an int wider than 2^48 needs.
- `as_str` gives the vm's own bytes. A 0 follows them, so `as_str(v).data` is a `str` as well.
- `item` counts from 0, as the host does. A program counts the same array from 1.
- `put` and `push` hold a value to the type of the field or the array, and give 0 when it does not fit. `failure` says why.
- `at` and `put` work on plain records and strict ones alike.
- `next` reads a record whose keys the host does not know. Start `place` at 0 and call it until it gives 0:

  ```mach
  var place: u64      = 0;
  var key:   vm.Value = vm.NIL;
  var value: vm.Value = vm.NIL;
  for (vm.next(?script, table, ?place, ?key, ?value)) { show(vm.as_str(key), value); }
  ```

  A plain record gives its keys in the order they were added, and a key is any value, not only text. A strict record gives each field by its name. Setting a key the record has is safe while stepping. Adding one is not: the walk may then miss a key.
- `make` gives each field its default, exactly as `name{}` does in the program. It runs no code of the program, so it cannot fail and a native can use it.
- `array` gives `nil` until the vm holds a program.
- `array` makes a `[]any`, which a program's `[]str` refuses. To hand a program a typed array, find its item type with `type` and make the array with `array_of`:

  ```mach
  val words: vm.Value = vm.array_of(?script, vm.type(?script, "main", "str"));
  vm.push(?script, words, vm.str(?script, view.of("one")));
  ```

  `type` reads a type as source writes it: `num`, `str`, `[]num`, `@str`, or a type the file names, such as `player` or `[]player`. Built-in types read the same in any file. The program has an array type only where it names one, so `[][]str` is found only in a program that writes it, and no program can need one it never names. A function type cannot be named this way. `type` gives `NO_TYPE` and `failure` says why when there is no such type. `array_of` of `NO_TYPE` gives `nil`, so the two can be chained. A type stays good while the vm holds the program it was found in.
- The text given to `fail` is copied, so it can be built in a buffer of the native's own.

### How long a value lasts

A value the vm hands over stays good until the host's next call into the vm, `collect` included. To keep one longer, `hold(vm, v)` it, and `drop(vm, v)` it when done. A value held twice is dropped twice. Either takes the same short time however many values are held, so a host can keep thousands of functions to call later, and a native on any thread may do either.

### Records of the host

`from` and `into` carry a whole record across in one call, field by field, by name.

```mach
rec Config {
    title:  View;
    width:  f64;
    height: f64;
}

var settings: Config;
vm.into[Config](?script, vm.get(?script, "game", "SETTINGS"), ?settings);
val made: vm.Value = vm.from[Config](?script, ?settings);
```

A field is a number of any kind, a `u1`, a `View`, a `vm.Value` or another record. An integer field is an `int` in the program, and `into` takes an `int` or a whole `num` for one. `from` also takes a `str` field. `into` gives 0 when a key is absent or of another kind, and leaves that field as it was. A `View` field is given the vm's own bytes, which last as long as the value does.

## Reaching into a program

| Call | Does |
|---|---|
| `get(vm, file, name)` | a top-level variable's value, or a function. `nil` when there is none |
| `set(vm, file, name, v)` | gives a top-level variable a value of its type |
| `call(vm, f, out, ...)` | calls a function and waits for it |
| `drain(vm)` | runs the tasks a program left behind until none can go on |

`file` is the path a `use` would name the file by: `"game"` for the program's first file `game.mevl`, `"lib.shapes"` for `lib/shapes.mevl`.

`call` takes its values as they come: a `vm.Value`, an `f64`, an `f32`, an `i64`, a `u64`, an `i32`, a `u32`, a `u1`, a `str` or a `View`. Anything else does not compile. An integer is an `int`, which a `num` parameter takes as the same number, and a `u64` keeps its 64 bits. The result goes to `out` unless that is `nil`. A value the call leaves out arrives as `nil`, and takes its default if it has one.

`call` gives 0 when the program failed. `failure` is then the message with its trace, and `thrown` the `err` itself. `set` refuses a name in capitals, since a program can never assign one again either.

A failed task nothing waits on is written to `err` when the call that ran it returns.

## Shipping a compiled program

`mevl build game.mevl` writes `game.mevlc`, one file that holds the whole program: every file it uses, and no source. Its bytes are an image as they are: a host reads the file and hands them to `load`.

To carry it inside the host, embed it:

```mach
#[embed("../../script/game.mevlc")]
val GAME: [_]u8;

vm.load(?script, Image{data: ?GAME[0], len: $length_of(GAME)});
```

`load` copies the image, so the embedded bytes may sit anywhere, read-only memory included. `demo/embedding/mach.toml` has a build step that compiles the script whenever it changes, before the host is built.

An image lists the natives its program names, and a host that lacks one refuses it. It is otherwise trusted: `load` checks that it is an image of this version, not that its instructions are sound. Load only images you built.

Source is the other way round. `mevl.compile` puts it through the compiler, which lets a program do only what the language allows, so compile source the host did not write, such as mods, and load the image that gives. Nothing looks at bytes to decide which they are: `compile.source` and `compile.text` refuse compiled bytes, and `load` refuses source.
