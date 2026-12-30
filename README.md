<p align="center">
  <img src="media/icon.png" width="96" height="96" alt="">
</p>

<h1 align="center">Bot Dock</h1>

<p align="center">
  Your Orca bots on the edge of your Mac screen. Read their chats, answer their questions and write back from any app.
</p>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/version-0.2.1-1a7f45?style=flat-square&amp;labelColor=1f232b" alt="Version 0.2.1"></a>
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
    <img src="docs/images/hero-light.gif" alt="A code editor on a Mac desktop with four bot tiles on the right edge. The pointer rests on a tile and its chat grows out of the edge while a reply is being written. The pointer moves to the next tile and the chat changes to a question with options. A click on the first option starts a countdown of three seconds, then the answer is sent. The pointer leaves and the chat shrinks back" width="100%">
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
- **Answering questions.** See the whole question and pick an option, or write your own. You get three seconds to cancel. If the question changed meanwhile, nothing is sent.
- **Writing back.** Type and press Enter. Drag files in or paste a picture. When the bot is busy, your message waits in line, or goes in at once if you say so. The dock never brings Orca to the front, unless you press a button that opens Orca.
- **Room to read.** Make the chat larger with one button, or drag its edge.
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
        <img src="docs/images/ask-light.png" alt="A card that says Waiting for you, with the bot's question, two options with a star on the first, and Other">
      </picture>
      <br><strong>Answer what it asks</strong><br>One click, and three seconds to change your mind.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/busy-dark.png">
        <img src="docs/images/busy-light.png" alt="A busy bot's chat with one queued message, and a second one in the box with a Say it now button above it">
      </picture>
      <br><strong>Write while it works</strong><br>Wait in line, or say it now.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/images/files-dark.png">
        <img src="docs/images/files-light.png" alt="A message with a pasted picture and a PDF attached, ready to send">
      </picture>
      <br><strong>Send files and pictures</strong><br>Drag them in, or paste.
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

- **It reads** through the `orca` CLI: your bots, their chats, their open questions, and which agents run. It also reads the pictures you gave your bots from `~/.orca/bots`, and pictures in chats from a few folders that [docs/privacy.md](docs/privacy.md#what-it-reads) lists.
- **It sends** with one command, `agent send`, and only what you typed or picked: a message when you press Enter or a send button, or an answer three seconds after you pick it.
- **It never** sends anything by itself, picks an answer for you, allows or denies a permission, types into a terminal, or starts or stops an agent. It makes no network connection of its own, and it saves no chats to disk. Pictures you paste are kept for up to a week.

To open and close, it watches where the pointer is and when you click outside it, in every app. It does not watch what you type in other apps. The full version is in [docs/privacy.md](docs/privacy.md).

## Requirements and limits

- macOS 14 or later, Orca 1.4.300 or later in an Applications folder, and the Xcode Command Line Tools. It has run on one Mac so far: Apple silicon, macOS 27.
- **Permission prompts are answered in Orca only.** So are questions a bot asks in the middle of its work. The dock shows them with "Open in Orca".
- It can't stop a bot that is working, and can't start or close a chat.
- Orca hands out the newest 100 entries of a chat, tool calls included. Anything older that the dock has not read is in Orca.
- Bots on another computer can't get files from this Mac.
- Charts and pages that a bot made for Orca show as a card with their title.
- The first list of bots can take a few seconds. Until then the dock shows a loading state.
- Bots that use one of Orca's built-in mascots, and bots on another computer, show their first letter.
- While you keep a chat open and the pointer is over it, Esc closes the chat and does not reach the app in front.

**This is an early version, and little of it has been tried on a real screen.** Seen working on a real Mac so far: it installs and builds, it sits on the right edge, it lists the bots of two computers, it does not take the keyboard from the app in front, it uses almost no CPU while idle, two answers picked in the dock reached the chats that asked, and one typed message in Chinese, sent while the bot was busy, waited in line and arrived.

Everything else is covered by tests or by pictures drawn off screen. That includes messages to a bot on another computer, "Say it now", `/compact`, attaching files, dragging, the left edge and the top. These are the most likely to surprise you:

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
