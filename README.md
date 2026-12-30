<p align="center">
  <img src="media/icon.png" width="96" height="96" alt="">
</p>

<h1 align="center">Bot Dock</h1>

<p align="center">
  Your Orca bots on the edge of your Mac screen. Point at one to read its chat, and write back from any app.
</p>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/version-0.1.0-1a7f45?style=flat-square&amp;labelColor=1f232b" alt="Version 0.1.0"></a>
  <a href="#requirements-and-limits"><img src="https://img.shields.io/badge/Orca-1.4.300%2B-2f6fd6?style=flat-square&amp;labelColor=1f232b" alt="Orca 1.4.300+"></a>
  <a href="#requirements-and-limits"><img src="https://img.shields.io/badge/platform-macOS-4b5363?style=flat-square&amp;labelColor=1f232b" alt="macOS"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-f5c211?style=flat-square&amp;labelColor=1f232b" alt="MIT license"></a>
  <a href="#develop"><img src="https://img.shields.io/badge/dependencies-none-1a7f45?style=flat-square&amp;labelColor=1f232b" alt="No dependencies"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#what-you-get">What you get</a> ·
  <a href="#what-it-can-do-and-what-it-never-does">What it can do</a> ·
  <a href="#docs">Docs</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.gif">
    <img src="docs/images/hero-light.gif" alt="A code editor on a Mac desktop with four bot tiles on the right edge. The pointer rests on a tile and its chat grows out of the edge while a reply is being written. The pointer moves to the next tile and the chat changes to a question that waits for an answer. The pointer leaves and the chat shrinks back" width="100%">
  </picture>
</p>

<p align="center">
  <sub>Sample data on a drawn desktop, at real speed. The other pictures show sample data too.</sub>
</p>

> [!IMPORTANT]
> **macOS only.** Bot Dock needs Apple's Xcode Command Line Tools, because it is built on your Mac the first time it starts. That takes about a minute.

## Install

**1. Get the Command Line Tools,** if you don't have them:

```sh
xcode-select --install
```

**2. Install the plugin:**

```sh
orca plugin install ClayGao/orca-bot-dock
```

Bot Dock runs its own code, so the first run stops, lists what it would be allowed to do, and prints the same command ending in `--approve <fingerprint>`. Read the list, then run that command.

**3. Wait for the first build.** Orca's status bar says "Bot Dock: building…", and then the dock slides in on the right edge of your screen.

To update later, run `orca plugin update <plugin-key>`. The [guide](docs/guide.md#update) covers updating and removing.

## What you get

- **All your bots in one place.** One tile per bot: its picture, or its first letter. A green dot means running, a yellow "Reply" label means it waits for you, and a hollow dot means idle.
- **A chat when you point.** Rest the pointer on a tile and its chat grows out of the edge. Move away and it shrinks back. Click the tile to keep it open.
- **Replies as they are written.** New text appears by itself while the chat is open.
- **Writing back.** Type and press Enter. The dock never brings Orca to the front, unless you press a button that opens Orca.
- **Questions that wait for you.** The chat shows what the bot asks, with a button that opens it in Orca. **You can't pick an answer in the dock yet.** That is being worked on for the next version.
- **Your own spot.** Left edge, right edge or top. Drag the dock there, and it remembers.
- **Bots on your other computers.** Bots on a computer paired with Orca are in the same dock.

<table>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/chat-dark.png">
        <img src="docs/images/chat-light.png" alt="A bot's chat open next to the tiles on the right edge, with a typed message ready to send">
      </picture>
      <br><strong>Read and write back</strong><br>Lists, tables, code and links look the way they should.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/ask-dark.png">
        <img src="docs/images/ask-light.png" alt="A card that says Waiting for you, with the bot's question and an Open in Orca button">
      </picture>
      <br><strong>See who waits for you</strong><br>Read the question here, and answer it in Orca.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/drag-dark.gif">
        <img src="docs/images/drag-light.gif" alt="The pointer drags the dock by the small arc at its end, from the right edge to the top of the screen and back">
      </picture>
      <br><strong>Drag it anywhere on the edge</strong><br>Hold the small arc at the end of the dock.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/top-dark.png">
        <img src="docs/images/top-light.png" alt="The dock at the top of the screen, with small tiles, the words 1 waiting, and a chat open below">
      </picture>
      <br><strong>At the top</strong><br>Smaller tiles, and a count of what waits or runs.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/left-dark.png">
        <img src="docs/images/left-light.png" alt="The dock on the left edge with a chat open to its right">
      </picture>
      <br><strong>On the left</strong><br>The same dock, the other way round.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/paired-dark.png">
        <img src="docs/images/paired-light.png" alt="A chat with a bot whose name is followed by the name of the computer it runs on, Studio Mac">
      </picture>
      <br><strong>On another computer</strong><br>The computer's name stands next to the bot's.
    </td>
  </tr>
</table>

The [guide](docs/guide.md) covers everything else.

## What it can do, and what it never does

Orca lists these before you approve:

| Orca asks for | Bot Dock uses it to |
|---|---|
| `trusted-worker` | Run its worker, a Node.js process on your machine, which builds and starts the small Mac program that draws the dock. That program runs the `orca` CLI |
| `agent:read` | Refresh when an agent's status changes |

- **It reads** through the `orca` CLI: your bots, their chats, their open questions, and which agents run. It also reads the pictures you gave your bots from `~/.orca/bots`.
- **It sends** with one command, `agent send`, and only the message you typed, when you press Enter or the send button.
- **It never** sends anything by itself, answers a question for you, types into a terminal, or starts or stops an agent. It makes no network connection of its own, and it saves no chats to disk.

To open and close, it watches where the pointer is and when you click outside it, in every app. It does not watch what you type in other apps. The full version is in [docs/privacy.md](docs/privacy.md).

## Requirements and limits

- macOS 14 or later, Orca 1.4.300 or later in `/Applications`, and the Xcode Command Line Tools. It has run on one Mac so far: Apple silicon, macOS 27.
- **You can't answer a question by picking an option.** Read it in the dock and answer it in Orca.
- The first list of bots can take a few seconds. Until then the dock shows a loading state.
- Bots that use one of Orca's built-in mascots, and bots on another computer, show their first letter.
- While you keep a chat open and the pointer is over it, Esc closes the chat and does not reach the app in front.

**This is a first version, and little of it has been tried on a real screen.** Seen working on a real Mac so far: it installs and builds, it sits on the right edge, it lists the bots of two computers, it does not take the keyboard from the app in front, and it uses almost no CPU while idle.

Everything else is covered by tests or by pictures drawn off screen. That includes sending a message, dragging, the left edge and the top. These are the most likely to surprise you:

- a screen with a notch
- full-screen apps
- several desktops (Spaces)
- a paired computer that goes offline
- closing by itself when you turn off or remove the plugin, or quit Orca

If something goes wrong for you, please [open an issue](https://github.com/ClayGao/orca-bot-dock/issues).

## Docs

| Document | What is in it |
|---|---|
| [Guide](docs/guide.md) | How to use it, every button and key, other computers, updating and removing |
| [Privacy](docs/privacy.md) | What it reads, what it sends, what it keeps, and what it never does |
| [Commands](docs/commands.md) | Every `orca` command it runs, and the one that writes |
| [Development](docs/development.md) | Build, test, and make the pictures |
| [Verification](docs/verification.md) | What was checked about Orca and macOS, and what was not |

## Develop

Needs the Xcode Command Line Tools and Node 22 or later. There is nothing to install.

```sh
scripts/build.sh
scripts/test.sh
orca plugin validate . --json
```

The tests use a stand-in for `orca` and open no window. The rest is in [docs/development.md](docs/development.md). Never put real CLI output in this repository.

## License

MIT. See [LICENSE](LICENSE).
