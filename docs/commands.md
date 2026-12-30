# Commands

Every program Bot Dock runs, and when. The `orca` commands are built and checked in [`native/Core/Commands.swift`](../native/Core/Commands.swift) and run by [`native/Core/Runner.swift`](../native/Core/Runner.swift).

## The one that writes

| Command | When |
|---|---|
| `orca agent send --id orca_session_id:<id> --text=<your text> --json` | You press Enter or the send button. Or three seconds after you picked an answer, when you did not cancel |
| `orca agent send --id orca_session_id:<id> --text=<your text> --now --json` | You press "Say it now" or Cmd+Enter while the bot is busy |
| `orca agent send --id orca_session_id:<id> --text=<your text> --retry-request <id> --json` | You press "Try again" and Orca gave the first try a request id. With the same id, Orca can recognise the repeat |
| `orca agent send --id orca_session_id:<id> --text=<your text> --now --retry-request <id> --json` | The same, for "Say it now" |

These are four forms of the same command. **No other command here sends or changes text.**

## The one that moves Orca's window

| Command | When |
|---|---|
| `orca bot chats open orca_session_id:<id> --bot <bot> --focus --json` | You press "Open in Orca" on a question. It shows that chat in Orca. It is never used for a bot on another computer. There the dock opens the link `orca://bot/<id>`, with `?botItem=<number>` for a question |

## The ones that only read

| Command | What for | How often |
|---|---|---|
| `orca bot list --json` | The bots, and the computers they are on | Every 5 minutes. Every 2 minutes while a computer is missing |
| `orca agent list --json` | Which chats run or wait | Every 10 s, or 2.5 s while a chat is open. Also right after Orca reports a change |
| `orca bot item list --bot <bot> --limit 100 --json` | Questions that wait for you | Every 20 s for each bot, and right after Orca reports a change |
| `orca bot chats --bot <bot> --json` | The bot's open chats and their titles | Every 60 s for each bot |
| `orca agent read orca_session_id:<id> --limit 100 --json` | The newest 100 entries of one chat | While that chat is open: every 0.7 s when the bot is writing, else 2.5 s. Once when you first point at a tile, and once right before a message is sent |
| `orca bot item show <uid> --json`<br>`orca bot item show <uid> --after e<n> --json` | One whole question: background, options, and whether it is still open | When you open the chat of a bot that asks, when the question changes, and right before an answer is sent. More than once when it has many events |
| `orca bot item show <number> --json` | The title and description of an item | When you click a link to it in a chat |
| `orca plugin list --json` | Whether Bot Dock is still turned on | Only while no worker is connected: after 0.6, 2 and 5 s, then every 45 s |

A command that fails is tried again more slowly, up to once a minute.

## Bots on another computer

For a bot on a paired computer, `agent list`, `bot item list`, `bot item show`, `bot chats`, `agent read` and `agent send` get `--environment <computer>` before `--json`. They run less often: `agent list` every 20 s, or 5 s while one of its bots is open, `bot item list` every 60 s, and `bot chats` every 2 minutes. While the computer can't be reached, only `agent list` is tried, after 30, 60, 120, 240 and then every 300 s.

## How a command is run

- The program starts `orca` directly, by its full path, never through a shell. The path is the one Orca names in `ORCA_CLI_COMMAND`, or else `/Applications/Orca.app/Contents/Resources/bin/orca`, or the same path in the Applications folder of your home folder.
- Right before it runs, every command is compared with the fixed list of forms above. Anything else is refused.
- Ids must be UUIDs. A bot or computer name can't start with `-` or hold hidden characters, so it can't be read as an option.
- Your text is always one argument that starts with `--text=`. It is at most 24,000 characters, and can't hold hidden characters or start with `/`. Only `/compact` alone passes, never with `--now` or as an answer, and only when the chat's agent is on the list in [`Commands.swift`](../native/Core/Commands.swift). The agent goes along with the command to this last check. When it is unknown, nothing is sent.
- `orca` gets a short list of environment variables: `PATH`, `HOME`, `USER`, `LOGNAME`, `TMPDIR`, `LANG` and `ORCA_USER_DATA_PATH`.
- A command may take 15 s, and `agent send` 75 s. After that it is stopped.

## The fields it keeps

[`native/Core/Records.swift`](../native/Core/Records.swift) picks these out of what `orca` prints, and drops the rest.

| Command | Fields |
|---|---|
| `bot list` | Bot id and name, the computer it is on, and the names of computers that can't be reached |
| `agent list` | Chat id, state, and which agent it is, such as `claude` |
| `bot item list` | For items that wait for you: the question, how many more there are, and the chat it belongs to |
| `bot item show` | For a question: the background, each part with its options, the recommended one, whether it was answered, and the chat that asked. For a link: number, title, status, description and what counts as done |
| `bot chats` | Chat id, title, home or not, closed or not, last activity |
| `agent read` | Which agent it is, whether it is running, the messages, the names of tools, open questions and errors. Mail between agents is cut to its subject |
| `agent send` | Whether it was accepted, whether it was queued, and the request id when it was not accepted |
| `plugin list` | Bot Dock's own status |

## Other programs

The worker runs these, and nothing else:

| Program | When |
|---|---|
| `/usr/bin/xcode-select -p` | Before a build, to see whether the Command Line Tools are there |
| `/bin/bash scripts/build.sh` | At the first start, and after an update that changes the program. It runs `swiftc`, `strip` and `codesign` (with no developer identity) on your Mac |
| The program it built, `bot-dock-<hash>` | To show the dock |

Inside Orca, the worker listens to `agent.status.changed`, adds four commands to Orca, and updates its own status bar item. It also writes a short code to the plugin log when something goes wrong. It uses no other Orca API.
