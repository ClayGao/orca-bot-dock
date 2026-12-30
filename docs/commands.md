# Commands

Every program Bot Dock runs, and when. The `orca` commands are built and checked in [`native/Core/Commands.swift`](../native/Core/Commands.swift) and run by [`native/Core/Runner.swift`](../native/Core/Runner.swift).

## The one that writes

| Command | When |
|---|---|
| `orca agent send --id orca_session_id:<id> --text=<your text> --json` | You press Enter or the send button |
| `orca agent send --id orca_session_id:<id> --text=<your text> --retry-request <id> --json` | You press "Try again" and Orca gave the first try a request id. With the same id, Orca can recognise the repeat |

These are two forms of the same command. **No other command here sends or changes text.**

## The one that moves Orca's window

| Command | When |
|---|---|
| `orca bot chats open orca_session_id:<id> --bot <bot> --focus --json` | You press "Open in Orca" on a question. It shows that chat in Orca. It is never used for a bot on another computer |

## The ones that only read

| Command | What for | How often |
|---|---|---|
| `orca bot list --json` | The bots, and the computers they are on | Every 5 minutes. Every 2 minutes while a computer is missing |
| `orca agent list --json` | Which chats run or wait | Every 10 s, or 2.5 s while a chat is open. Also right after Orca reports a change |
| `orca bot item list --bot <bot> --limit 100 --json` | Questions that wait for you | Every 20 s for each bot, and right after Orca reports a change |
| `orca bot chats --bot <bot> --json` | The bot's open chats and their titles | Every 60 s for each bot |
| `orca agent read orca_session_id:<id> --limit 60 --json` | The newest 60 entries of one chat | While that chat is open: every 0.7 s when the bot is writing, else 2.5 s. Once when you first point at a tile, and once right before a message is sent |
| `orca plugin list --json` | Whether Bot Dock is still turned on | Only while no worker is connected: after 0.6, 2 and 5 s, then every 45 s |

A command that fails is tried again more slowly, up to once a minute.

## Bots on another computer

For a bot on a paired computer, `agent list`, `bot item list`, `bot chats`, `agent read` and `agent send` get `--environment <computer>` before `--json`. They run less often: `agent list` every 20 s, or 5 s while one of its bots is open, `bot item list` every 60 s, and `bot chats` every 2 minutes. While the computer can't be reached, only `agent list` is tried, after 30, 60, 120, 240 and then every 300 s.

## How a command is run

- The program starts `orca` directly, by its full path, never through a shell. The path is the one Orca names in `ORCA_CLI_COMMAND`, or else `/Applications/Orca.app/Contents/Resources/bin/orca`.
- Right before it runs, every command is compared with the fixed list of forms above. Anything else is refused.
- Ids must be UUIDs. A bot or computer name can't start with `-` or hold hidden characters, so it can't be read as an option.
- Your text is always one argument that starts with `--text=`. It is at most 24,000 characters, and can't start with `/` or hold hidden characters.
- `orca` gets a short list of environment variables: `PATH`, `HOME`, `USER`, `LOGNAME`, `TMPDIR`, `LANG` and `ORCA_USER_DATA_PATH`. For the tests, names that start with `FAKE_ORCA_` are passed on too; the worker never sets them.
- A command may take 15 s, and `agent send` 75 s. After that it is stopped.

## The fields it keeps

[`native/Core/Records.swift`](../native/Core/Records.swift) picks these out of what `orca` prints, and drops the rest.

| Command | Fields |
|---|---|
| `bot list` | Bot id and name, the computer it is on, and the names of computers that can't be reached |
| `agent list` | Chat id and state |
| `bot item list` | For items that wait for you: the question, how many more there are, and the chat it belongs to |
| `bot chats` | Chat id, title, home or not, closed or not, last activity |
| `agent read` | Whether it is running, the messages, open questions and errors. Mail between agents is cut to its subject |
| `agent send` | Whether it was accepted, and the request id when it was not |
| `plugin list` | Bot Dock's own status |

## Other programs

The worker runs these, and nothing else:

| Program | When |
|---|---|
| `/usr/bin/xcode-select -p` | Before a build, to see whether the Command Line Tools are there |
| `/bin/bash scripts/build.sh` | At the first start, and after an update that changes the program. It runs `swiftc`, `strip` and `codesign` (with no developer identity) on your Mac |
| The program it built, `bot-dock-<hash>` | To show the dock |

Inside Orca, the worker listens to `agent.status.changed`, adds four commands to Orca, and updates its own status bar item. It also writes a short code to the plugin log when something goes wrong. It uses no other Orca API.
