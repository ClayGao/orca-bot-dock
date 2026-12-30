# What it reads, what it sends, what it keeps, and what it never does

Bot Dock has two parts: a worker that Orca starts, and a small Mac program that draws the dock. The worker builds, starts and stops the program. The program talks to Orca through the `orca` CLI on your Mac.

## What it reads

- **Through the `orca` CLI:** your bots, their open chats, the newest messages of the chat you look at, their open questions, which agents run, and the list of installed plugins. The last one tells the dock whether it is still turned on. [commands.md](commands.md) lists every command.
- **From disk, without the CLI:** `bot.json` and `avatar.png` in the folders of `~/.orca/bots`, to show the pictures you gave your bots.
- **From macOS:** your screens' sizes, names and notch, your preferred language, and the Reduce Motion setting.
- **The pointer:** where it is, and when you press a mouse button outside the dock, in every app. This opens and closes chats and lets clicks pass through the empty space around the dock. It does not see what you click on, and positions are not saved or sent.
- **One key outside its own window:** Esc, and only while you keep a chat open and the pointer is over the dock. It does not watch any other key you press in another app.

macOS asks for no Accessibility or Screen Recording permission, and Bot Dock does not use either.

## What it sends

One command writes: `agent send`. It runs only when you press Enter or the send button, or "Try again" on a message that did not arrive.

- The bot gets the words you typed, without spaces and empty lines at the start and end. Tabs become two spaces.
- The text is one argument and never passes through a shell, so it can't run as a command. Text that starts with `/` or has hidden characters is refused.
- Right before sending, the dock reads the chat once. When that chat has stopped at a question or a permission prompt, nothing is sent.
- Pressing twice quickly sends once.

"Open in Orca" runs a command that shows a chat in Orca's window, and brings Orca to the front. It sends no text. A link in a chat opens in your browser when you click it, and only when it starts with `http://` or `https://`.

## What it keeps

Everything is in `~/Library/Application Support/bot-dock`:

| File | What is in it |
|---|---|
| `bin/` | The program that was built on your Mac |
| `prefs.json` | The edge, the place on each edge, the name of the display you picked, and whether the dock is hidden |
| `lock` | Nothing. It makes sure only one dock runs |
| `s` | The socket the worker talks to the program through. Only your own user can open it |

Chats, questions and what you type stay in memory and are gone when the dock quits. The worker logs one short code when something goes wrong, never text from a chat.

`orca plugin uninstall` does not delete this folder. The [guide](guide.md#turn-it-off-or-remove-it) says how.

## The network

Bot Dock opens no network connection of its own, collects no usage data, and reads no passwords, tokens or keys. When a bot is on another computer, Orca talks to that computer. The dock only names it in the command.

## What it never does

- It never sends anything by itself. Every message starts with your press.
- It never answers a question or a permission prompt.
- It never types into a terminal, starts or stops an agent, or creates or changes a bot, a chat or a work item.
- It never saves a chat to disk.
