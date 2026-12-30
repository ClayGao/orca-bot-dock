# Guide

Everything the dock can do. To install Bot Dock, see the [README](../README.md#install). The pictures use sample data.

## The tiles

One tile per bot, with the bot's picture or its first letter.

| Mark | Means |
|---|---|
| Green dot | One of its chats is running |
| Yellow "Reply" label, or a yellow dot at the top of the screen | It waits for you |
| Hollow dot | Idle |
| Grey tile, no mark | Its computer can't be reached, or Orca is not running |

At the top of the screen, the dock also says how many things wait for you, or how many bots run when nothing waits.

## Open and close a chat

- **Point at a tile.** Its chat grows out of the edge after a short moment, so passing over the dock opens nothing. Point at another tile and the chat changes.
- **Move away** and it shrinks back.
- **Click a tile** to keep its chat open while you do something else. Typing in it or opening a menu keeps it open too. Click the same tile again to close it.
- **Close it** with ×, with Esc, or by clicking anywhere outside.

The dock does not take the keyboard until you click into the message box. When the chat closes, the keyboard goes back to the app you were in.

## Read

- The chat shows its newest messages, with headings, lists, tables, code and links. A link opens in your browser.
- "Replying…" means the bot is writing. New text appears as Orca reports it.
- Mail from other agents is one line with its subject.
- The name under the bot's name is the chat you are in. Click it to switch to another open chat of the same bot.

## Write

Type in the box at the bottom and press Enter or the arrow button.

- **What you typed stays** when the chat closes, until you send it or the dock quits.
- **When the bot is busy,** it reads your message after its current reply. The dock says so.
- **Some text is refused:** text that starts with `/`, text with hidden characters, and very long text.
- **When a message does not arrive,** the dock says "Not sent", with "Try again" and "Remove".
- **When Orca can't say whether it arrived,** the dock says "Not sure it arrived". "Try again" is there only when Orca can recognise the repeat, so your bot doesn't get it twice.

## When a bot waits for you

A card in the chat shows the question. Press "Open in Orca" to go to that chat and answer there. **You can't pick an answer in the dock in this version.** When the chat itself has stopped at a question or a permission prompt, a message you type there is not sent, and the dock asks you to answer in Orca first.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/ask-dark.png">
  <img src="images/ask-light.png" alt="A card that says Waiting for you, with the bot's question and an Open in Orca button" width="660">
</picture>

## Move the dock

- **Drag it.** Hold the small arc at the end of the dock and move along the edge, or to the left edge, the right edge or the top. The dock always stays on an edge. Near the middle of an edge it stops exactly in the middle.
- **Use the menu.** Press "…" in a chat, or right-click a tile, and pick Left, Top or Right.
- **Use a command.** In Orca, run "Bot Dock: Move to the Left Edge", "Bot Dock: Move to the Right Edge" or "Bot Dock: Move to the Top".

It remembers the place on each edge. With more than one display connected, the same menu lets you pick the display. Dragging stays on one display.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/options-dark.png">
  <img src="images/options-light.png" alt="The menu, with the positions Left, Top and Right, and Hide Bot Dock" width="660">
</picture>

## Hide it

Pick "Hide Bot Dock" in the "…" menu, click "Bot Dock" in Orca's status bar, or run "Bot Dock: Show or Hide" in Orca. The status bar item and that command also bring it back. A hidden dock stays hidden after a restart.

## Bots on another computer

Bots on a computer paired with Orca are in the dock too, with the computer's name next to theirs. Reading and writing work the same. Two things are different:

- **Questions.** The card tells you which computer to answer on, and has no button.
- **Speed.** The dock asks other computers less often, so a change there can take longer to show.

**When a computer can't be reached,** its tiles go grey and the rest of the dock keeps working. You can still read what was loaded before, but not send. The dock tries again by itself, after 30 seconds at first and then less often, up to every 5 minutes. When a chat was never loaded, "Try now" asks at once. This has been tested with a stand-in, not with a real computer that went offline.

## Keys and gestures

| Do this | To |
|---|---|
| Point at a tile | Open its chat |
| Click a tile | Keep its chat open, or close it again |
| Right-click a tile | Open the menu |
| Drag the arc at the end of the dock | Move the dock |
| Click outside the dock | Close the chat |
| Enter | Send |
| Shift+Enter | Start a new line |
| Esc | Close the chat, while you type in it, or while you keep it open and point at it |
| Cmd+C, X, V, A, Z and Shift+Cmd+Z | Copy, cut, paste, select all, undo and redo in the message box |

## When something is wrong

Bot Dock's item in Orca's status bar turns amber, and its tooltip says why. Click it to try again.

| The tooltip says | What to do |
|---|---|
| It needs the Xcode Command Line Tools | Run `xcode-select --install`, then click the item |
| It could not be built | Click to try again. If it fails again, please [open an issue](https://github.com/ClayGao/orca-bot-dock/issues) |
| It stopped several times | It crashed 3 times within 5 minutes and is left alone until you click |
| It did not start | Click to try again |

`orca plugin list` shows the plugin and its key, and `orca plugin logs <plugin-key>` shows its last messages.

## Update

```sh
orca plugin update <plugin-key>
```

When the new version changes the Mac program, it is built again at the next start, which takes about a minute. The old build is deleted. Your position is kept. Orca asks for approval again only when a new version wants more access than you approved. The [changelog](../CHANGELOG.md) says what each version changes.

## Turn it off or remove it

To turn it off and keep it installed:

```sh
orca plugin disable <plugin-key>
```

To remove it:

```sh
orca plugin uninstall <plugin-key>
```

The dock notices this and quits by itself within a few seconds. This is tested with a stand-in, not yet in a real Orca. If it stays, quit "bot-dock" in Activity Monitor.

Orca does not delete the program that was built on your Mac, or the saved position. Once the dock is gone, remove them with:

```sh
rm -r ~/Library/Application\ Support/bot-dock
```
