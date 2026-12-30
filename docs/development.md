# Development

Needs macOS, the Xcode Command Line Tools and Node 22 or later. There is nothing to install: the repository has no dependencies.

```sh
scripts/build.sh      # writes build/bot-dock, in about a minute
scripts/test.sh       # every test, with a stand-in for orca. Opens no window
```

`FAST=1 scripts/build.sh build/dev` makes a quicker build without optimization.

## Where things are

| Path | What |
|---|---|
| `src/` | The plugin worker: build, start, control and stop the program |
| `native/Core/` | Springs, outline, hover rules, Markdown, `orca` commands, sending. `Tuning.swift` holds the delays, springs, sizes and how often things are read |
| `native/App/` | Views, the window, drawing off screen, measuring |
| `native/Tests/`, `test/` | Tests for the program and for the worker |
| `scripts/` | Build, test and picture scripts |

## Loading it into Orca

```sh
orca plugin validate . --json
orca plugin inspect . --json
orca plugin dev load .
```

The last command stops the first time, lists what the plugin may do, and prints the command that approves it. After that the worker builds the program and the dock appears. It replaces a dock from an installed Bot Dock, because both use the same folder.

## Drawing without a window

One picture, with sample data:

```sh
build/bot-dock --render open --out open.png --place right --desk desktop --lang en
```

`--render all` with a folder writes every scene. `--film open` with a folder writes one picture per frame. `build/bot-dock --help` prints every option.

**`scripts/pictures.sh`** makes every picture in `docs/images/` and `media/`. It needs `ffmpeg` and `rsvg-convert`, takes about a minute, and opens no window. The sample bots, the desktop and the pointer's route are in `native/App/Showcase.swift`. The dock itself is drawn by the same code that runs in Orca.

**`scripts/scenes.sh <folder> <scene…>`** draws the scenes you name, in English and Chinese, into `out/<folder>/`.

**`scripts/media.sh`** writes a larger set of plain pictures and films to `out/`, to look at while changing the dock.

Orca's limits for the pictures in `media/`: the icon is square, at least 128×128 and at most 256 KB; each screenshot is at least 1280×800 and at most 1536 KB; the cover is at least 800×500 and at most 1024 KB.

## Measuring on a real screen

**This one shows the dock,** with sample data, for about a minute. Then it writes dropped frames and idle CPU to the file:

```sh
build/bot-dock --measure measure.txt
```

## Rules

- Never put real CLI output, bot names or chats in this repository. Tests and pictures use made-up data.
- A new `orca` command needs a form in `Commands.swift`, a test, and a line in [commands.md](commands.md).
- What is known about Orca and macOS, and what is only assumed, is in [verification.md](verification.md).
