# Verification

What was checked about Orca and macOS while building 0.1.0 to 0.2.1, how, and what is still open. Checked on 2026-12-29 and 2026-12-30, on one Mac with Apple silicon, macOS 27, Swift 6.2.1 from the Command Line Tools, and Orca 1.4.324 to 1.4.326.

## Seen on a real Mac

- It installs from a folder, builds, and shows on the right edge.
- It lists bots from two computers: the Mac itself and a paired one.
- It does not take the keyboard from the app in front.
- It uses almost no CPU while idle.
- Picking an answer. On 2026-12-30, two real questions were answered with a click in the dock, and both answers reached the chat, 4 and 7 seconds later.
- Sending a message you typed. On 2026-12-30, one message in Chinese was sent while the bot was busy. The dock showed it as "Queued", and it reached the chat when the bot had finished its reply.

## Not tried on a real screen

- A screen with a notch, full-screen apps, and several desktops (Spaces).
- A paired computer that goes offline.
- Turning the plugin off, removing it, quitting Orca, and force quitting Orca.
- A second Mac, an Intel Mac, and any macOS before 27. The program is built for macOS 14 or later.
- Installing from GitHub from start to end.
- The left edge and the top, and dragging the dock.
- A message to a bot on another computer, "Say it now", `/compact`, "Open in Orca", and switching between chats.
- Dragging files onto the dock, and whether macOS asks before the dock reads a pasted picture.
- Esc, clicks that pass through the empty space around the dock, and the keyboard going back to the app in front.
- VoiceOver. A test only reads what the dock reports to it.
- Input methods: pressing Enter while one is still composing. Also more than one display, and dropped frames.

These parts have tests or pictures drawn off screen. That shows the logic and the look, not how macOS behaves.

## Does the program outlive the worker, and when does it stop?

It outlives it. A test plugin was run in Orca's own plugin runtime, outside Orca, and its worker was ended in three ways:

| How the worker ended | `deactivate()` ran | The program after it |
|---|---|---|
| Orca's `shutdown` message | yes | alive |
| `SIGKILL` | no | alive |
| Its parent process ended | yes | alive |

A lost connection says that the worker is gone, but not why. So the program decides by itself:

1. It watches Orca's process and quits when that ends.
2. While no worker is connected, it asks `orca plugin list --json`. It stays for the states `idle`, `running` and `restarting`, and quits for anything else.
3. Only one program runs at a time, held by a file lock. A new worker connects to the one that is there.

## Can a program outside an Orca terminal run `orca` commands?

Yes, with no environment variables and no token. `agent list` and `bot item list` took about 0.2 s. `bot list` took 2 to 4 s, so it is asked rarely.

## Can `agent read` see a reply that is still being written?

Yes. The newest message of one chat grew every 0.4 to 0.8 s, after about 10 s without any text. The dock shows text as it is read, and "Replying…" before the first words. Only one agent, Claude, was tried.

## Does macOS block a program without a developer signature?

Not when it was built on the same Mac. The build has an ad-hoc signature and no quarantine attribute, and runs. A binary downloaded with a browser would be blocked, so this repository holds source only.

## Bots on a paired computer

"Read in the code" means Orca's shipped files, not a live test.

- `bot list` includes these bots, with the name to pass on as `--environment`. Every other command answers for this computer only, unless it gets that option.
- `agent.status.changed` reports this computer only (read in the code). So other computers are asked on a timer.
- `bot chats open --focus` acts on the other computer's Orca window (from its help, and read in the code). So the dock never runs it for another computer. It opens `orca://bot/<id>` instead, which looks for the bot on every connected computer and opens it in this Mac's Orca (read in the code). Tested with a stand-in only.
- When a computer can't be reached, `bot list` drops its bots and names it as unreachable. The dock keeps the bots it already knew and greys them.
- When a reply is lost on the way, the dock treats the message as maybe sent, and offers "Try again" only when Orca gave it a request id.

## Answering a question from the dock

Checked on 2026-12-30 with Orca 1.4.326. While it was built, real questions were only read.

- `bot item show <uid> --after e<N-1>` returns the question event `e<N>` first, and everything after it. `data.ask` holds `context` and `questions[]` with `prompt`, `options[{label, detail}]` and `recommended`. It took 0.1 to 0.25 s. Some questions have no options, and some are plain text without `data.ask`; those are shown, and answered in the message box.
- The answer is an ordinary message to the chat that asked: the option word for word, then `(Answer to item #N, question: …)`.
- **A question or a permission in the middle of a turn gets no button.** `agent send` hands Orca a new user turn (read in the code). Orca answers those two through `agentSession.respondToQuestion` and `agentSession.respondToApproval`, which no `orca` command offers. In the dock they have no key to answer with, so no code path leads from them to a send.
- Nothing is sent when the fresh read fails, when the question's words differ from what was on screen, or when its chat is closed, moved or waits for something else.
- **Tried on a real Mac:** two questions, answered with a click in the dock. Both answers reached the chat, 4 and 7 seconds later. Nothing else about answering was tried for real.

## Reading in the dock

Checked on 2026-12-30 with Orca 1.4.326.

- `agent read` returns at most 100 entries, tools included, and has no way to page back. In real chats that were cut there, 100 entries held 13 to 53 messages. So the dock asks for 100 each time (0.10 s, as fast as 60). It keeps what it read, up to 600 entries for each chat, and joins new entries on. A reopened chat with a gap starts over; the dock never hides a gap. **The first read of a chat full of tool calls can show fewer than 15 messages.** Nothing documented gives more.
- Entries have no ids. They are joined by comparing texts. The last one may have grown.
- `[words](item:27)` is Orca's own link to an item. `bot item show 27` answers for closed items too.
- Pictures are shown only from Orca's chat folders, `~/.orca` and the temporary folders, on this computer. Files elsewhere, such as in Documents, are not touched, because macOS could ask for permission. Web pictures are links, because the dock makes no network connection.

### Could the dock draw `::orca-visual` itself?

**Possible, but not worth it yet.** Nothing was built or run. This is from Orca's description of the format and from Apple's WebKit features.

- *Safe enough:* a `WKWebView` can get the page as a string, with no base address, JavaScript off, a non-persistent store, every navigation refused, and a rule that blocks all loads. Then it has no network and no file access, and the dock reads the one file itself.
- *But it would often be wrong:* pages may use inline scripts and libraries from five web hosts. With both blocked, many charts would be empty. Allowing scripts without network would show some of them.
- *Finding the file is guesswork:* the message has only a file name. Orca keeps one folder per chat, and how the folder's name follows from the chat is not documented. The files of a bot on another computer are not here at all.
- *Cost:* WebKit starts extra processes for a page, in a dock that now idles at about 0.02 s of CPU in 40 s.

A documented command that returns the page would change this. Until then the card shows the title and says that it is in Orca.

## Writing in the dock

Checked on 2026-12-30 by reading the code of Orca 1.4.326. One typed message was sent to a real bot that was busy: it waited in line and arrived. **No file, "Say it now" or `/compact` was sent to a real bot, so everything here about what a bot does with them still needs a real try.**

**Files.** Orca writes a path into the text as `@/path`, or `@"/a path"` when it has a space or an `@`. A path with `"` is written `@'…'`, and one with both quotes escapes the `"`. The dock writes the same forms, one per line under the text. `agent send` takes text only. So a picture arrives as a path the bot opens itself, not as the picture that Orca's own field attaches. The dock's folder is outside a bot's own folders, so a bot with strict permissions may have to ask before it opens a file.

**`/` commands.** `agent send` handles two texts itself:

| Typed | In `agent send` | In the dock |
|---|---|---|
| `/compact` alone, for an agent on the list below | Becomes Orca's real compact command. With `--now` it would be plain text | Allowed in the message field, never as "Say it now" |
| `/compact` alone, for any other agent | Plain text to the bot | Refused, "use it in Orca". The same when the agent is not known yet |
| `/clear` (also `/new` for some agents) | Refused by Orca | Refused, "clear it in Orca" |
| `/compact` with words after it, `/plan`, `/model` and others that Orca's own field handles itself | Plain text to the bot | Refused, because it is not the same |
| Skills and other commands | Plain text. Not known to be the same | Refused |

An option or an "Other…" answer can never be a command, `/compact` included.

**Agents that take `/compact`,** by the name `agent list` gives them: `antigravity`, `claude`, `codebuddy`, `codex`, `copilot`, `devin`, `droid`, `goose`, `grok`, `hermes`, `kilo`, `kimi`, `mimo-code`, `minimax-code`, `muse`, `omp`, `opencode`, `opencode2`, `pi`, `qwen-code` and `zcode`. In Orca 1.4.326, `agent send` turns `/compact` into the command when the chat's agent has `capabilities.compact`, and these 21 have it. Chats with `aug`, `cline`, `cursor`, `dsh`, `gemini`, `kiro` and `qoder-cn` do not. **Another Orca version can have another list.** The dock does not check the version, here or on a paired computer.

The dock takes the agent from `agent list`. An old chat that is no longer in that list has no known agent, so `/compact` is refused there too. Right before it sends `/compact`, it compares that with the agent named by `agent read`. If they differ, nothing is sent. "Try again" after an unclear reply does not read the chat again. It looks at the list and uses the same request id.

**Versions.** `--now`, `bot item show --after` and the 100-entry limit were only looked at in Orca 1.4.326, although the manifest accepts 1.4.300 and later.

**In line, or now.** Orca's reply to a send says whether the message was queued. The dock shows that, and falls back to whether the bot was working. A queued message stays in sight while the bot works. `--now` steers the running turn. A repeat after an unclear reply keeps `--now` and the same request ID.

**Only a real screen can show:** dragging from Finder onto the dock, whether macOS asks before the dock reads a pasted picture, and Enter while a real input method is still composing. The tests use a made-up drag, a private clipboard and marked text in an unshown field.

## Speed

- Laying out one frame of an opening chat with 24 long messages took 0.8 ms in the middle and 7.5 ms at worst, off screen, without the time the graphics card needs. Getting such a chat ready takes up to 46 ms once, when the pointer reaches the tile and before the chat opens.
- Idle for 40 s, without a window, with several bots on two computers: the program used 0.03 s of CPU, and the `orca` commands it ran used 0.26 s.
