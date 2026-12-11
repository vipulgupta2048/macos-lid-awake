<div align="center">

<img src="assets/logo.svg" alt="macos-lid-awake logo" width="128" height="128">

# macos-lid-awake

**Close the lid. Your agents keep working.**

Keep your MacBook awake with the lid closed (no external display needed) while Claude Code, Codex,
Command Code and other agents work, then let it sleep the moment they finish.
Plain Bash and Swift you can read in ten minutes.

[![macOS](https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white)](#requirements)
[![Apple silicon](https://img.shields.io/badge/Apple%20silicon-arm64-555555)](#requirements)
[![Shell](https://img.shields.io/badge/made%20with-bash%20%2B%20swift-4EAA25?logo=gnubash&logoColor=white)](lid-awake)
[![Raycast](https://img.shields.io/badge/Raycast-extension-FF6363?logo=raycast&logoColor=white)](#raycast)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

<p align="center"><img src="assets/summary.png" alt="Lid Awake features at a glance: agent-aware mode, 20% battery cutoff, timers, Raycast toggle, heat guard, screen goes dark when closed, scoped sudo, sleep always comes back" width="100%"></p>

---

## Why

macOS puts a MacBook to sleep the moment you close the lid, and on battery without an external display
nothing in userland can stop it. `caffeinate`, Amphetamine's normal mode and "keep awake" settings only block
*idle* sleep. Closing the lid is a separate path ("Clamshell Sleep" in `pmset -g log`).

The one switch that works is `pmset -a disablesleep 1`. It needs root, and leaving it on by accident
drains your battery in a bag. `lid-awake` wraps it with the guard rails you want, and can switch it for you
based on whether your agents are actually working.

## Features

| | |
|---|---|
| 🤖 **Agent-aware mode** | `lid-awake auto` keeps the Mac awake only while an agent is *working*, then lets it sleep (and sleeps right away if the lid is closed). |
| 🌙 **Lid closed, Mac awake** | Works on battery with no external display. |
| ⏱️ **Timers** | `lid-awake on 2h`, `auto 8h`. The time left shows in Raycast. |
| 🔑 **No password after setup** | A sudoers rule allows exactly `pmset -a disablesleep 1` and `0`, nothing else. |
| 🖤 **Goes dark when closed** | Screen and keyboard backlight dim to zero when the lid closes and come back when it opens. |
| 👀 **Peek, then decide** | Open the lid to check on your agents and it asks *Keep it on?* No answer within 60 s keeps it on. |
| 🔋 **Battery cutoff** | At 20% on battery it turns itself off and tells you, and the Mac sleeps if the lid is closed. |
| 🌡️ **Heat guard** | Warns when the Mac runs hot, turns off when it gets critical. |
| 🛟 **Can't get stuck on** | Sleep comes back if the watcher stops for any reason, and a login job restores it after a reboot. |
| ⚡ **Raycast** | Commands, a menu bar and a root-search widget showing which agents are working. |

## Quick start

```bash
git clone https://github.com/vipulgupta2048/macos-lid-awake.git
cd macos-lid-awake
./install.sh          # asks for your admin password once
lid-awake auto        # awake while your agents work
```

Close the lid. Your agents keep running, and the Mac sleeps when they're done.

## Usage

```bash
lid-awake auto [8h]     # awake only while agents are working (optional cap)
lid-awake on [2h]       # awake no matter what (optional timer: 2h, 90m, 1h30m)
lid-awake off           # normal sleep again
lid-awake toggle [2h]
lid-awake status        # 🤖 Auto · working: claude codex · 3h 12m left · 🔋 74%
lid-awake agents        # which agents are working right now
```

### Agent-aware mode

Every 20 seconds `lid-awake` looks at the agent and orchestrator processes on your Mac. One counts as
**working** when, since the last check, it moved more than 4 KB of network traffic (a model streaming its reply)
or the tools it started used more than a second of CPU (tests, builds). An idle session waiting at its prompt
moves almost nothing, so it doesn't keep the Mac awake. After 5 minutes with nothing working, sleep is allowed
again. If the lid is closed, the Mac goes to sleep right away and you get a notification.

Recognized out of the box:

| Agents | Orchestrators |
|---|---|
| Claude Code (CLI and desktop app sessions), Codex, Command Code, OpenCode, Gemini CLI, Qwen Code, Amp, Aider, Goose, Crush, Droid, Cursor Agent, Copilot CLI, Kiro, Auggie, Cline, Kilo, OpenHands | Herdr, Conductor, Claude Squad, Vibe Kanban |

Missing one? Add its process name to `AGENTS_EXTRA` in the config.

### Raycast

`install.sh` also installs a **Lid Awake** Raycast extension (when Raycast and npm are present):

| Command | What it does |
|---|---|
| **Keep Awake for Agents** | Agent-aware mode. Optional argument: a cap, e.g. `8h`. |
| **Keep Awake** | Awake no matter what. Optional argument: a timer, e.g. `2h`. |
| **Allow Sleep** | Turns it off. |
| **Lid Awake Menu Bar** | Status in the menu bar (working agents, time left, battery) with one-click actions. Run it once to pin it. |
| **Lid Awake widget** | A card in Raycast's root search: mode, agents working, time left, battery and heat, live every 5 s, with actions to switch modes. Add it with **Manage Widgets**. |

The extension calls the `lid-awake` command, so install that first. Its source is in [`raycast/`](raycast).

## Configuration

`~/.config/lid-awake/config` (created on install). Changes apply the next time you turn it on.

| Setting | Default | |
|---|---|---|
| `BATTERY_FLOOR` | `20` | Turn off at or below this % on battery (`0` = never) |
| `ASK_ON_LID_OPEN` | `1` | Manual mode: ask *Keep it on?* when the lid opens |
| `ASK_TIMEOUT` | `60` | Seconds before the question gives up (keeps it on) |
| `DIM_ON_LID_CLOSE` | `1` | Darken screen and keyboard light while the lid is closed |
| `HEAT_GUARD` | `1` | Warn when hot, turn off when critical |
| `IDLE_GRACE` | `300` | Auto mode: seconds with no agent working before sleep is allowed |
| `AGENT_NET_BYTES` | `4096` | Auto mode: network bytes per check that count as working |
| `AGENT_CPU_SECONDS` | `1` | Auto mode: tool CPU seconds per check that count as working |
| `AGENTS_EXTRA` | `""` | More agent or orchestrator process names, space separated |

## How it works

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Off
    Off --> Awake: lid-awake on
    Off --> Auto: lid-awake auto
    state Auto {
        direction LR
        Working --> Idle: nothing working for 5 min / sleep allowed
        Idle --> Working: an agent starts working / stay awake
    }
    Awake --> Off: off · "Turn Off" · timer · battery · heat
    Auto --> Off: off · timer · battery · heat
```

`lid-awake on` or `auto` starts a small watcher as a launchd job. It polls the lid (`AppleClamshellState`) and
battery every 2 seconds, and agents and heat every 20. **Awake mode lives exactly as long as the watcher:**
whenever it exits (off, timer, battery, heat, crash, logout) its exit trap turns sleep back on and restores
brightness.

Brightness and heat go through a ~100-line Swift helper using the private `DisplayServices` and
`KeyboardBrightnessClient` APIs and `ProcessInfo.thermalState`. It checks every private method's type encoding
before calling it and leaves a light alone if the API has changed.

## What gets installed

| Path | What |
|---|---|
| `/etc/sudoers.d/lid-awake` | Lets your user run `pmset -a disablesleep 1` and `0` without a password. Validated with `visudo` first. |
| `~/.local/share/lid-awake/` | The script, the helper and its source. |
| `~/.local/bin/lid-awake` | Symlink to the command. |
| `~/Library/LaunchAgents/com.local.lid-awake.login.plist` | Turns sleep back on at login if a reboot left it off. |
| `~/.config/lid-awake/config` | Your settings. |
| `~/.config/raycast/extensions/lid-awake` | The Raycast extension (built from `raycast/`). |

Logs go to `~/.local/state/lid-awake/lid-awake.log`.

## Security notes

- The sudoers rule matches **exact arguments**, so `sudo -n pmset` with anything else still asks for a password.
- One trade-off: any process running as you can now toggle `disablesleep` without a password. It can't do anything else with that rule.
- Agent detection only reads process names and per-process traffic counters (`ps`, `nettop`). It never looks at what agents send.
- Nothing talks to the network, and nothing runs as root except those two `pmset` commands.

## Compared to

| | Lid closed | Agent-aware | Dims screen | Battery cutoff | Timers | Heat | Needs |
|---|---|---|---|---|---|---|---|
| **macos-lid-awake** | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | Script + one password |
| [Doorstopper](https://www.raycast.com/roele/doorstopper) (Raycast) | ✅ | — | — | ✅ ¹ | ✅ | — | Raycast menu bar running |
| [Clamshell](https://clamshell.dev) | ✅ | — | — | — | — | ✅ | Paid app |
| [Insomnia](https://github.com/krishhgg/Insomnia) | ✅ | — | ✅ | ✅ | ✅ | ✅ | Menu bar app |
| `caffeinate`, Amphetamine (normal mode) | — | — | — | — | ✅ | — | |

¹ Only while its menu bar command is running.

## Uninstall

```bash
~/.local/share/lid-awake/uninstall.sh
```

This removes the sudoers rule (one password prompt), the login job, the command and the Raycast extension.
Your config and the files in `~/.local/share/lid-awake` stay; delete them if you like.

## Requirements

- A MacBook with Apple silicon, tested on macOS 26 (Tahoe)
- Xcode Command Line Tools for `swiftc` (`xcode-select --install`)
- Admin rights, once, for the sudoers rule

## Good to know

- **Heat:** a closed MacBook awake in a bag gets warm. The heat guard helps, but use it on a desk.
- **Not lid-related?** If your Mac sleeps with the lid *open*, that's idle sleep: `caffeinate -dims <cmd>` is enough.
- **Managed Macs:** if your organization enforces energy settings by MDM, check with IT before using this.

## Credits

The brightness approach and API checks come from [Insomnia](https://github.com/krishhgg/Insomnia) by Krish Garg
(MIT), a full menu bar app for the same problem.

## License

[MIT](LICENSE)
