# Changelog

## 0.2.1

- **A ring shows which bot is open.** It is soft while the pointer keeps the chat open, and clear once you click to keep it. When you switch bots, it fades out on one tile and grows out of the other.
- The open bot's tile reports itself as selected to VoiceOver.
- When a bot is removed and another takes its place in the list, the open chat of the removed bot now closes.

## 0.2.0

- **Answer questions in the dock.** The card shows the whole question with every option, the recommended one and "Other…" for your own words. After you pick, it waits three seconds, and you can cancel. Then it reads the question again: if it changed or was already answered, nothing is sent.
- Questions with several parts, questions where you can pick more than one, and several questions for one bot.
- Permission prompts, and questions a bot asks in the middle of its work, still get their answer in Orca.
- Chats read as they do in Orca: headings, nested lists, checklists, quotes, a copy button on code, pictures, and links to items that open in the dock. One line names the tool a bot is using.
- Earlier messages: the dock reads the newest 100 entries and keeps what it has read while it runs.
- A larger size, with a button or by dragging an edge. It is remembered.
- A message to a busy bot waits in line and says so. "Say it now" puts it into the work that is running.
- Drag files onto a chat, or paste pictures and files. Only for bots on this Mac.
- `/compact` works in the message box, for bots whose agent has that command in Orca, such as Claude. Other `/` commands are refused with the reason.
- "Open in Orca" also works for bots on another computer.
- The words of a chat appear together with its shape. Before, the shape was empty at first.
- Orca is also found in the Applications folder of your home folder.

## 0.1.0

First release. macOS only.

- One tile per Orca bot on the left edge, the right edge or the top of the screen, with its picture or first letter, and a mark for running, waiting for you, or idle.
- Point at a tile to open its chat, click to keep it open. Esc, × or a click elsewhere closes it.
- Read the chat with lists, tables, code and links. New replies appear by themselves.
- Write back with Enter. A message that did not arrive says so, and offers "Try again" when that is safe.
- See the question a bot waits on, with a button that opens it in Orca. You can't pick an answer in the dock yet.
- Switch between a bot's open chats.
- Drag the dock along an edge or to another one, or pick a side in the menu or with an Orca command. It remembers the place.
- Bots on computers paired with Orca, with the computer's name next to theirs. When a computer can't be reached, only its bots go grey.
- English and Traditional Chinese, following the system. Follows Reduce Motion.
- Built on your Mac at the first start. Needs the Xcode Command Line Tools.
