# Verification

What was checked about Orca and macOS while building 0.1.0, how, and what is still open. Checked on 2026-12-29 and 2026-12-30, on one Mac with Apple silicon, macOS 27, Swift 6.2.1 from the Command Line Tools, and Orca 1.4.324 to 1.4.326.

## Seen on a real Mac

- It installs from a folder, builds, and shows on the right edge.
- It lists bots from two computers: the Mac itself and a paired one.
- It does not take the keyboard from the app in front.
- It uses almost no CPU while idle.

## Not tried on a real screen

- A screen with a notch, full-screen apps, and several desktops (Spaces).
- A paired computer that goes offline.
- Turning the plugin off, removing it, quitting Orca, and force quitting Orca.
- A second Mac, an Intel Mac, and any macOS before 27. The program is built for macOS 14 or later.
- Installing from GitHub from start to end.
- The left edge and the top, and dragging the dock.
- Sending a message, "Open in Orca", and switching between chats.
- Esc, clicks that pass through the empty space around the dock, and the keyboard going back to the app in front.
- Input methods, more than one display, and dropped frames.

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
- `bot chats open --focus` acts on the other computer's Orca window (from its help, and read in the code). So the dock says where to answer, and shows no button.
- When a computer can't be reached, `bot list` drops its bots and names it as unreachable. The dock keeps the bots it already knew and greys them.
- When a reply is lost on the way, the dock treats the message as maybe sent, and offers "Try again" only when Orca gave it a request id.

## Speed

- Laying out one frame took 0.5 ms in the middle and 2 to 6 ms at worst, off screen, without the time the graphics card needs.
- Idle for 40 s, without a window, with several bots on two computers: the program used 0.03 s of CPU, and the `orca` commands it ran used 0.26 s.
