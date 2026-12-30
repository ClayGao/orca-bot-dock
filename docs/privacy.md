# What it reads, what it sends, what it keeps, and what it never does

Bot Dock has two parts: a worker that Orca starts, and a small Mac program that draws the dock. The worker builds, starts and stops the program. The program talks to Orca through the `orca` CLI on your Mac.

## What it reads

- **Through the `orca` CLI:** your bots, their open chats, the newest messages of the chat you look at, their open questions, the items that a link in a chat points to, which agents run, and the list of installed plugins. The last one tells the dock whether it is still turned on. [commands.md](commands.md) lists every command.
- **From disk, without the CLI:** `bot.json` and `avatar.png` in the folders of `~/.orca/bots`, to show the pictures you gave your bots.
- **Pictures in chats:** when a message of a bot on this Mac shows a picture, the dock reads that file from disk. It does so only for picture files of at most 24 MB that really are in one of these folders, also after following links:
  - `~/Library/Application Support/orca/chat-scratch`
  - `~/Library/Application Support/orca/agent-session-attachments`
  - `~/.orca`
  - `/private/tmp` and `/private/var/folders`, the temporary folders

  A picture anywhere else, such as in Documents, is not read; you see its name. A picture on the web is never fetched; you see a link.
- **The clipboard,** only when you press Cmd+V in a text box of the dock.
- **From macOS:** your screens' sizes, names and notch, your preferred language, and the Reduce Motion setting.
- **The pointer:** where it is, and when you press a mouse button outside the dock, in every app. This opens and closes chats and lets clicks pass through the empty space around the dock. It does not see what you click on, and positions are not saved or sent.
- **One key outside its own window:** Esc, and only while you keep a chat open and the pointer is over the dock. It does not watch any other key you press in another app.

macOS asks for no Accessibility or Screen Recording permission, and Bot Dock does not use either.

## What it sends

One command writes: `agent send`. It runs only after your press: Enter, a send button, "Say it now", "Try again" on something that may not have arrived, or an option of a question. An answer waits three seconds first, and you can cancel it.

- The bot gets the words you typed, without spaces and empty lines at the start and end. Tabs become two spaces.
- An answer is the option word for word, or your own words, and one line that names the item and the question. Right before it is sent, the question is read again. If it changed or already has an answer, nothing is sent.
- For a file, the bot gets its path. The dock does not open, copy or upload the file. Files are not taken for a bot on another computer.
- The text is one argument and never passes through a shell, so it can't run as a command. Text with hidden characters is refused, and so is text that starts with `/`. The one exception is `/compact` on its own, typed in the message box, for an agent that has this command in Orca.
- Right before sending, the dock reads the chat once. When that chat has stopped at a question or a permission prompt, nothing is sent.
- Pressing twice quickly sends once.

"Open in Orca" runs a command that shows a chat in Orca's window, and brings Orca to the front. For a bot on another computer it opens an `orca://bot/…` link in Orca instead. It sends no text. A link in a chat opens in your browser when you click it, and only when it starts with `http://` or `https://`.

## What it keeps

Everything is in `~/Library/Application Support/bot-dock`:

| File | What is in it |
|---|---|
| `bin/` | The program that was built on your Mac |
| `prefs.json` | The edge, the place on each edge, the size you chose, the name of the display you picked, and whether the dock is hidden |
| `pasted/` | Pictures you pasted, so the bot can open them. Only your own user can read them. One is deleted at once when you take it out of the box. The others are deleted after 7 days, the next time the dock starts or saves a picture |
| `lock` | Nothing. It makes sure only one dock runs |
| `s` | The socket the worker talks to the program through. Only your own user can open it |

Chats, questions and what you type stay in memory and are gone when the dock quits. The worker logs one short code when something goes wrong, never text from a chat.

`orca plugin uninstall` does not delete this folder. The [guide](guide.md#turn-it-off-or-remove-it) says how.

## The network

Bot Dock opens no network connection of its own, collects no usage data, and reads no passwords, tokens or keys. When a bot is on another computer, Orca talks to that computer. The dock only names it in the command.

## What it never does

- It never sends anything by itself. Every message starts with your press.
- It never picks an answer for you, and it can't allow or deny a permission prompt. That is only done in Orca.
- It never types into a terminal, starts or stops an agent, or creates or changes a bot, a chat or a work item.
- It never saves a chat to disk. A picture you paste is the only thing from a message that it saves.
