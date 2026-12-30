# The mevl command

One program does everything outside a host: `mevl`. Run with no command it lists them.

| Command | Does |
|---|---|
| `mevl run <file> [-O<0-2>] [-t <threads>]` | runs a program, from source or compiled |
| `mevl build <file> [-o <out>] [-O<0-2>]` | compiles a program to one file a host can load or embed |
| `mevl check <file>` | reports a program's problems without running it |
| `mevl fmt <file> [-w \| -c]` | prints a file in the one layout. `-w` rewrites it, `-c` only checks |
| `mevl dump <file> [-O<0-2>]` | shows the instructions a program compiles to |
| `mevl lsp [--use <dir>]` | serves an editor over stdin and stdout |
| `mevl version` | prints the version |

It exits with 0 when all went well, 1 when the program or the file had a problem, and 64 when the command line made no sense.

## Running and building

`<file>` is a program's first file. The files it uses are found from the folder that file is in, so `use lib.shapes` means `lib/shapes.mevl` beside it.

A `<file>` of `-` is the program on stdin, for every command that takes one. The files it uses are found from the folder the command runs in, and its problems are shown under the name `<stdin>`. `mevl build -` needs `-o`, having no file to write beside.

`mevl build game.mevl` writes `game.mevlc` beside the source, or the file `-o` names. The result holds the whole program, with every file it uses, and `mevl run` takes it in place of the source, as a host's `load` takes its bytes. Its extension is `.mevlc`.

`-O` picks how much the optimizer does. Without it everything is on.

| Level | Does |
|---|---|
| `-O0` | nothing |
| `-O1` | works out what is known before the program runs, removes code that cannot run, shortens jumps and reuses checked positions |
| `-O2` | also puts small functions in place of calls to them |

No level changes what a program does or says, the place a failure names included. `mevl dump` at each level shows the difference.

`-t` sets how many threads run tasks. Without it there is one for each processor.

## Scripts for a host

A host can hold source itself and hand it to its scripts, so a script may say `use host.api` for a file that is nowhere near it. The tools know of no host, and take the folder such files are in with `--use`:

```
mevl check --use decl script/intro.mevl
mevl lsp --use decl
```

A use path is looked up in that folder after `std` and before the program's own folder, the place a host's own files have. `use host.api` is `decl/host/api.mevl`. The flag goes with any command and can be given more than once, and the folders are tried in the order given.

The files are ordinary ones. A host writes there what it serves, or only what its scripts need to see of it: the `def`s, and each `fun` with no block. `mevl run` runs such a script only as far as the natives the command itself supplies, which are those of `std`.

## Problems

`mevl check` writes each problem as the file, the line and column, and what is wrong:

```
game.mevl:14:20: there is nothing named 'c' here
```

It reports every problem it finds in one go, in the file and in the files it uses.

## The one layout

`mevl fmt` has no options, so every mevl file looks the same. It works on the words of a file alone, so it lays out a file that has problems too. It never moves a line break. It sets the indent, the spaces inside a line and the blank lines. It lines up the types and values of neighbouring declarations, the values of neighbouring assignments, and the comments that follow neighbouring lines.

`mevl fmt -c` exits with 1 when a file is not in the layout, which is what a commit check wants.

`mevl fmt -` lays out the text on stdin and prints it, which is what an editor wants for a file that is not saved. There is no file for `-w` to rewrite, so the two together are refused.

## In an editor

`mevl lsp` is a language server. Any editor that speaks the protocol starts it and talks to it over stdin and stdout. It gives:

- problems as you type
- the one layout on format
- what a name means on hover, with the comment above its declaration
- go to definition, into other files
- every use of a name, and renaming one
- an outline of the file
- completion of names in reach, and of what follows a dot

For Neovim:

```lua
vim.filetype.add({ extension = { mevl = "mevl" } })
vim.api.nvim_create_autocmd("FileType", {
    pattern = "mevl",
    callback = function(args)
        vim.lsp.start({
            name = "mevl",
            cmd = { "mevl", "lsp" },
            root_dir = vim.fs.root(args.buf, { ".git" }),
        })
    end,
})
```

Helix, in `languages.toml`:

```toml
[language-server.mevl]
command = "mevl"
args = ["lsp"]

[[language]]
name = "mevl"
scope = "source.mevl"
file-types = ["mevl"]
comment-token = "#"
indent = { tab-width = 4, unit = "    " }
language-servers = ["mevl"]
auto-format = true
```

Start it as `mevl lsp --use <dir>` for scripts that use a host's own files, as [above](#scripts-for-a-host). Hover and definition then reach into that folder. A name declared there is not renamed, since the host knows what it serves by name.

There is no extension for VS Code yet. One needs only to start `mevl lsp` for `.mevl` files.

How the server reads a project:

- A program's `use` paths start from the folder of its first file, and nothing says which program a file open in an editor belongs to. The server takes the nearest folder at or above the file where every file it uses is found.
- Finding uses and renaming look through every `.mevl` file under the folder the editor has open. Folders whose names start with a dot are skipped, and so are `dep` and `out`, which a mach project fills with copies and build output.
- A rename is refused for a name of `std`, for a word of the language, and when it would add or remove capitals, since a name in capitals is a constant.
