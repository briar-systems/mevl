# How mevl is built

Source goes through one pipeline. Every tool is a consumer of some prefix of it.

```
text -> lexer -> parser -> checker -> tree passes -> emitter -> code passes -> image -> vm
        tokens   tree      typed tree                bytecode                  bytes
```

| Consumer | Uses |
|---|---|
| formatter | lexer |
| language server | lexer, parser, checker |
| `mevl check` | lexer, parser, checker |
| `mevl build` | everything up to the image |
| `mevl run`, an embedding host | the image and the vm |

Compiling always produces an image, and the vm only ever loads an image. Running from source is compiling to an image in memory and loading it, so the image path is the only path.

## Layout

| Directory | Holds |
|---|---|
| `src/core` | memory helpers, growable lists, byte buffers and views. No mevl knowledge |
| `src/front` | lexer, parser, tree, checker, diagnostics, and the program: its files and types |
| `src/opt` | the pass table, tree passes and code passes |
| `src/back` | the emitter |
| `src/image` | the instruction set and the image format |
| `src/image.mach` | `mevl.image`, the `Image` a host holds |
| `src/vm` | values, heap, objects, interpreter, scheduler, failures, and the two modules a native is written against |
| `src/vm.mach` | `mevl.vm`, what a host runs a program with: the vm put together with std |
| `src/compile.mach` | `mevl.compile`, what a host compiles source with |
| `src/std` | the standard library: `.mevl` declarations and their natives |
| `src/lsp` | the language server |
| `src/tool` | formatter, disassembler, problem printer, command line |
| `src/test` | the test harnesses |
| `src/build.mach` | source to image: the one place the pipeline is put together |

Nothing in `front`, `opt` or `back` knows about the vm, and nothing under `src/vm` knows about source text. They meet only at `image`, and so do `mevl.compile` and `mevl.vm`: neither imports the other, and a host that never compiles carries no compiler.

`src/bin` holds the entries of what is built: `main.mach` for the command and `lib.mach` for the static library.

## Front end rules

- The lexer keeps comments and line breaks as tokens. The parser skips what it does not need.
- Every tree node carries a byte span.
- Nothing in the front end prints or aborts. Problems are returned as a list of diagnostics, each a span and a message, and the parser carries on after one.
- There is no global state. One compile owns one arena, and everything it builds is freed with it.
- The checker writes each name's declaration and each expression's type onto the tree. Hover, definition, references and rename read them from there.

## Values

A value is 8 bytes. A number is its own float bits. Everything else lives in the top of the NaN space, which no float arithmetic produces.

| Bits | Value |
|---|---|
| below `0xFFFC_0000_0000_0000` | a number |
| `0xFFFC_0000_0000_0000` | `nil` |
| `0xFFFC_0000_0000_0001`, `..._0002` | `false`, `true` |
| `0xFFFD` or `0xFFFE` in the top 16 bits | an `int` from -2^48 to 2^48 - 1, as `INT + (n + 2^48)` |
| `0xFFFF` in the top 16 bits | a pointer to a heap object in the low 48 |

`nil` is a NaN, so arithmetic on typed numbers runs unchecked and only a NaN result takes the slow path, which tells `nil` apart from a real NaN. Numbers that enter from the host are made canonical first.

An `int` too wide for a value is boxed in a `K_INT` object. That only happens where an `int` becomes a value: inside an `any`, a `[]any`, a channel or a `rec`. `==` and record keys compare an `int` and a `num` by the number they are, so a whole float hashes as the `int` it equals.

## Two banks of registers

A typed `int` never is a value. Each frame has a bank of value registers, which the collector scans, and a bank of raw `i64` registers, which it never looks at. The emitter picks the bank by the type, so `int` arithmetic is one machine instruction with no tag and no test.

- A call's ints sit in the caller's int bank from `ibase`, as its values do from `base`. `callf` carries `ibase` in its `arg` word, and `call` in `c`. An `int` result comes back in the first int register of the row.
- A call made through an `any`, a host or `run` passes every argument as a value in declaration order. `wide.settle` sorts them into the two banks, takes the int default for a `nil`, and fails on a value an `int` place cannot take.
- A strict record lays out its value fields first and its int fields after, raw. The type record says how many are ints, and lists each field's place by the order it was declared in, which is the order it is shown and walked in.
- A `[]int` holds raw `i64`s and carries `RAW`, so the collector skips its items. A captured `int` is a `RAW` cell.
- A native with an `int` parameter or result is reached through a small function of the program that tags and untags around `calln`. Natives only see values.

## Types make the fast path

Mandatory types let the emitter pick the instruction, so nothing is rewritten at run time and an image can sit in read-only memory.

- Arithmetic on `num` is a float instruction and a NaN test.
- A field of a strict record is a slot load at an offset known when compiling.
- A call to a named function or a member of a strict type is a direct call.
- Only `any` takes the dynamic instructions, which look at the value.

The types must stay true at run time. Every way a wrong value could enter a typed place is checked: an `any` moving into a typed place, a write through `[]any` into an array of another type, and arguments of a call made through an `any`.

## Heap

Objects are cells in size-classed chunks, collected by a generational mark and sweep. A chunk's cells are handed out a batch at a time and the rest is left untouched, so a vm that allocates little pays for little. Marking stops the world, and only happens at a safepoint between instructions, never inside an allocation, so nothing is ever half built when the collector looks.

Each worker thread allocates from its own free lists and takes whole chunks from the shared heap under its lock.

Sweeping is lazy. The stop that ends marking only hands the chunks and big objects to the sweep. A thread that needs cells of a class sweeps that class's unswept chunks until one has room, and every batch of cells a thread takes also pays for one chunk of the sweep, or eight once a collection would be due. A thread claims a chunk under the heap's lock and sweeps it without the lock. A chunk found empty is set aside for whichever class next needs a chunk. Once the sweep is done, those past the room the program hands out before the next full collection, what may be promoted until then and a floor of young objects, are set aside to go back to the allocator, and each thread that takes cells gives back four of them, outside the lock. So threads do not give chunks back and ask for new ones in turn, and a sweep that empties gigabytes costs no one thread a long wait. A host's `collect` gives them all back at once. No collection starts until the sweep is done. What a mark means flips with each collection, so a sweep never writes the head of a live object, and a task setting a string's hash flag cannot race with it.

The heap timestamps the first allocation batch that requests a collection. The pause report separates that wait for workers to stop from tracing and sweeping. Explicit host collections without a pending request contribute no wait. The task gap includes scheduling delay. Stack tracing visits the live prefix, clears slots up to the highest register used since collection and retains the bounds of suspended frames for subsequent returns.

An object is young from when it is made until a collection marks it, and old after. A store over a value an object holds goes through `heap.store`, a store into a place that held none through `heap.write`, or `heap.write_ptr` for a buffer or table pointer, with no safepoint between barrier and store. A young value stored into an old object marks the object `REMEMBERED` and adds it to the storing thread's own list, with no atomics: two threads setting the bit at once set the same bit, and the only other flag a running task writes is a string's `HASHED`, and nothing is stored into a string. Stores into an object made since the last safepoint need no barrier, since it is young. Registers and globals are roots and take none. A task is remembered whole for each turn it is given, for the stack and fields it writes, and when it parks on a channel or another task, that owner is remembered, since its line of waiters is the way to the task. Each collection forgets what was remembered.

An array's run of more than 256 values, and a record's table of more than 256 entries, keeps a card byte for each 64 values it holds, after them. A store into such a run or table goes through `heap.store_card` or `heap.write_card`, with the card of the place it stores into, and a young value stored into the old array or record dirties that card besides remembering the object. A minor collection traces only the dirty cards of a remembered array or record whose run is old, and the whole of one whose run is young, since a new run is filled with no card dirtied. Every collection cleans the cards of what it forgets. A store into a run the array has since outgrown takes no card, as the array does not hold what it stored.

Most collections are minor. One is due each time 4 MB (the heap's floor) is handed out. A minor collection does not flip what a mark means, so every old object stays marked and is never traced. It traces from the roots, from each remembered object and from the task each worker away in a native holds, and marks only what is young. It sweeps only the chunks that handed out cells since the last collection, and the big objects made since, since nothing else can hold a young object. A chunk that handed out cells is always at the head of its class's spare line, so a minor sweep can take it out of the way. What a minor sweep finds alive is promoted. Once the promoted bytes pass what the last full collection found live, the next collection is full: it flips the mark, traces everything and sweeps every chunk, so the heap stays within about twice what is live. A host's `collect` is always full. If a full collection is marking, it finishes that one first, then collects from the roots as they are now, all before it gives back.

A full collection marks in stops of about 1 ms each (the heap's `budget`), one each time a quarter of the floor is handed out, with the tasks running between. The bytes count from the last collection, not the last stop. A native can hand out enough for many stops at once. The scheduler asks for each stop still due as it gives a task a turn, so the task checks the host's time between stops. A task about to call a native yields for a pending stop before the call, since it may allocate any amount before giving back.

A full collection marks a snapshot of everything that could be reached when it began. The first stop marks the roots and traces the tasks workers away in natives hold, since those may run on. While it marks, new objects are made marked, and `heap.store` logs the value it overwrites, as `heap.drop` does a value a pop or a channel take moves to a register, and a dead key a table copy leaves out. A task is scanned once before it next runs, by the thread that takes it or by the collector if it gets there first, so its registers and fields take no barrier. The logs are each thread's own list, drained in each stop. When nothing is left to trace, the roots are marked again, since a task woken from a channel's or a task's line of waiters stands in the ready line without having been logged. When that finds nothing more, the stop discloses lost failures and starts the sweep. A failed task nothing reaches is told of at the first collection after it, or at the next full one once it is old.

One thread marks while the others wait, so a stop lasts as long as the marking in it. `bench/pauses` measures it, on memory straight from the page allocator. The program holds a chain of small records of a chosen size and makes garbage steadily, keeping each of its last 16384 arrays a while, so that some die old and full collections come too. The heap counts the stops of minor and full collections and their time apart. Measured with a release build on a Ryzen 7 5800X3D, each case for a fixed time:

| Live | Tasks | Minor | Mean | Longest | Full stops | Mean | Longest |
|---|---|---|---|---|---|---|---|
| 18 MB | 1 | 384 | 0.26 ms | 0.50 ms | 241 | 0.92 ms | 1.0 ms |
| 145 MB | 1 | 765 | 0.26 ms | 0.49 ms | 534 | 0.99 ms | 1.0 ms |
| 1.4 GB | 1 | 3096 | 0.27 ms | 0.63 ms | 1939 | 1.0 ms | 1.0 ms |
| 117 MB | 16 | 1888 | 0.29 ms | 2.0 ms | 774 | 0.99 ms | 1.2 ms |
| 229 MB | 16 | 3526 | 0.28 ms | 2.4 ms | 1778 | 1.0 ms | 1.4 ms |
| 1.5 GB | 16 | 11572 | 0.29 ms | 7.5 ms | 6996 | 1.0 ms | 2.3 ms |
| 18 MB | 1, sparse | 460 | 0.014 ms | 0.041 ms | | | |

A full collection on `main` before this stopped the program for 31 ms at 100 MB and 305 ms at 1 GB in the same workload, and marks as fast overall: a whole one at 100 MB takes 32 to 35 ms either way. A minor stop grows with what lives through it, and with the dirty cards of what was remembered. One task stores into its ring about 20000 times between two minor collections, so the 16384 arrays the ring holds then are all young and every card is dirty, and each minor collection traces them all, about 9 ns each. Sixteen tasks share those stores, so each ring has only a few dirty cards: before cards, each minor collection traced every ring whole, a mean of 1.5 ms. The sparse case keeps an old array of a million slots and stores into one place of it for each 250 arrays it makes, about a hundred places between two minor collections. Traced whole, its minor stops were 0.41 ms each (#64). Waiting for every worker to reach a safepoint is 0.05 ms on average with sixteen tasks (#60).

### Staying safe under races

Tasks share the heap with no isolation, so every object keeps these rules. They are what "a race can lose a change but never breaks the vm" rests on.

- A value is one word and is read and written whole.
- A strict record has a fixed number of slots for its whole life.
- An array or plain record points at one buffer. The buffer carries its own capacity and never changes size. Growing makes a new buffer and swaps the pointer.
- A reader loads the buffer pointer once and checks its index against that buffer's own capacity.
- An old buffer is left for the collector and is never freed early. Since the collector only runs at safepoints, no reader can be holding one when it goes.
- A probe through a record's index stops after one pass of the index.
- Adding a key or an item takes the object's guard. Changing or removing an existing one is a single word store and takes nothing.

A removed key keeps its entry with a `nil` value, which reads the same as absent. Dead entries are dropped when the buffer is next rebuilt.

## Tasks

The vm owns every frame, so a call in mevl is never a call in mach and a waiting task is only an object. Worker threads take tasks from one shared queue. A task that waits is parked on what it waits for and the worker takes another.

The vm runs only inside a call from the host. When that call returns every worker is parked, so the host can read and change values with nothing moving under it. Stopping the workers for the host and for the collector is the same mechanism.

A host may give a call a turn at a time. When the turn is over, each worker puts its task back in line at its next look and takes no other, as when a call ends, and the call's own task is kept as the vm's `left` until the next turn.

## Image

An image is one block of bytes with a header and sections found by offset. It holds no pointers, so it loads with no parsing and no patching, straight from an embedded array.

Constant text is stored as finished objects marked static. The collector never marks or frees a static object, which is what lets them sit in read-only memory.

A strict type carries a default for every field as data, in `TypeRec.defaults`: a number, a text, a bool, a top-level variable to read, or an array or record to make new. The checker writes the default of the type where the source writes none, so the emitter and the vm never see a field or a variable without a value. `ops.strict` is the one place a strict record is made, for `name{}`, for `vm.make` and for the vm's own `err`, and it copies the defaults in with no code of the program run.

Natives are imported by name and bound when the image loads. A host that has not supplied a name refuses the image, and the import list is readable before anything runs.

Every word of code is an instruction, so a pass can walk a function without knowing any instruction's shape. One that needs more room than a word has is followed by an `arg` word.

## Interpreter

There are two of them, and they must agree.

`wide.step` runs one instruction, whole: every case, every failure, every wait. It is the definition of what an instruction does.

`exec.quickly` is a loop over the common instructions when they go the plain way: numbers that are numbers, items that exist, keys that are there, calls with room on the stack. It keeps where the task stands in locals. Anything it does not finish it hands to `wide.step` untouched, so it never fails and never waits.

A vm made `careful` skips the loop and runs every instruction through `wide.step`. The corpus runs every program both ways and demands the same output, which is what holds the two together. An instruction is added to `wide.step` first, and to the loop only when a measurement says it is worth it.

A task looks whether it should yield at backward jumps, loop turns and calls, so a loop with no call in it still makes way for the collector.

## Passes

A pass is one row of `PASSES` in `src/opt/passes.mach`: a name, the level it turns on at, and a function. A tree pass takes the checked program. A code pass takes one function's instructions as the emitter finishes it. Adding a pass is adding a row.

| Pass | Kind | Level | Does |
|---|---|---|---|
| `fold` | tree | 1 | works out operators on literals with the vm's own formulas, reads constants whose value is known, removes branches that cannot run and statements after a `ret` |
| `inline` | tree | 2 | puts a function that only gives back one small value in place of a call to it |
| `refold` | tree | 2 | `fold` again, for what the literals a call was given make known |
| `thread` | code | 1 | points a jump at where a chain of jumps ends |
| `sweep` | code | 1 | removes instructions nothing reaches |
| `positions` | code | 1 | reuses a checked position in the same block while its source and result registers are unchanged |

A pass must not change what a program does or says. Three things keep that honest:

- A constant is known only when its declaration is a literal that has surely run before any code could read it. A function can run before the line that declares a top-level name, and must then see `nil`.
- A backward jump is where a task yields, so `thread` never skips one.
- Code put in place of a call still fails as the called function. Each instruction's line record names the chain of calls it was inlined through, and a failure rebuilds the trace from it. `test/corpus/inlined.mevl` holds the trace of an inlined failure to that of a real call.

## Language server

`src/lsp` is a consumer of the front end and nothing else.

| File | Holds |
|---|---|
| `json.mach` | a reader that finds a value where it lies in the message, and a writer of text |
| `docs.mach` | the open files, uris, and places counted in UTF-16 units |
| `query.mach` | questions of a checked tree: every name written in a file with what it means, the names a place can see |
| `session.mach` | the server's state, and a program checked with one open file as its first |
| `answers.mach` | one function for each thing an editor asks about a place |
| `server.mach` | the table of methods, and `handle`: one message in, the answers out |
| `stdio.mach` | the loop that reads framed messages from stdin |

Hover, definition, references and rename all read one list: every place a name is written, paired with the declaration the checker tied it to. A new question of that kind is a filter over the list.

Every message is answered from a fresh check of the file as the editor has it, in memory that is dropped when the answer is sent. The front end is fast enough that nothing is cached, so nothing can be stale.

The front end is held to an editor's needs by `src/test/front.mach`, which cuts every corpus file short at many places and takes lines out of it, and demands that checking and formatting come back each time.

## Formatter

`src/tool/format.mach` works on tokens alone, which is why it lays out a file the parser would refuse. It cuts the tokens into lines where the text has them, gives each line an indent from the brackets and blocks open above it, writes the tokens of a line with one spacing, and then lines up columns between neighbours: the types and values of declarations, the values of assignments, and the comments that follow lines.

## Where a change goes

| To add | Touch |
|---|---|
| a function of `std` | its declaration in `src/std/<module>.mevl`, and for a native its function and its line of `install` in `src/std/<module>.mach` |
| a module of `std` | the two files, a line in `src/std/sources.mach` and one in `src/std/install.mach` |
| a built-in member, like `.len` or `.push()` | a row of `BUILTINS` in `src/front/tree.mach`, and its instruction |
| an instruction | a row of `INFO` in `src/image/code.mach` including its register effect (left out, it ends a block), its case in `wide.step`, and the emitter. The fast loop only if a measurement asks for it |
| an optimization | a row of `PASSES` in `src/opt/passes.mach` |
| a command | a row of `COMMANDS` in `src/tool/cli.mach` |
| something an editor asks | a row of `METHODS` in `src/lsp/server.mach`, and a function in `src/lsp/answers.mach` |
| a call for hosts | `src/vm.mach`, or `src/vm/handle.mach` and `src/vm/native.mach` forwarded from it |
| a case of the language | a line in a file of `test/corpus` |

## Tests

| Test | Checks |
|---|---|
| `corpus__plain`, `corpus__careful`, `corpus__image` | every file of `test/corpus` prints what its `#>` comments say, or fails as its `#!` comments say. Three ways: optimized on every thread, optimized through `wide.step` alone on one thread, and unoptimized through an image built and loaded |
| `front__broken` | the front end and the formatter on broken text |
| `front__layout` | every `.mevl` file in the repo is in the one layout |
| `host__*` | the host's side: calls, failures, natives, values, records, collecting, tasks, a vm in a bump allocator |
| `lsp__*` | the language server, a session at a time |

A corpus file is a program with its expected output beside each line, so adding a case is adding a line.
