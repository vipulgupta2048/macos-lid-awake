<div align="center">

<img src="assets/logo.svg" alt="macos-lid-awake logo" width="128" height="128">

# macos-lid-awake

**Close the lid. Your agents keep working.**

Keep your MacBook awake with the lid closed (no external display needed) so Claude Code, Codex
and other long-running jobs keep going. Plain Bash and Swift you can read in five minutes.

[![macOS](https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white)](#requirements)
[![Apple silicon](https://img.shields.io/badge/Apple%20silicon-arm64-555555)](#requirements)
[![Shell](https://img.shields.io/badge/made%20with-bash%20%2B%20swift-4EAA25?logo=gnubash&logoColor=white)](lid-awake)
[![Raycast](https://img.shields.io/badge/Raycast-script%20command-FF6363?logo=raycast&logoColor=white)](#raycast)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

---

## Why

macOS puts a MacBook to sleep the moment you close the lid, and on battery without an external display
nothing in userland can stop it. `caffeinate`, Amphetamine's normal mode and "keep awake" settings only block
*idle* sleep. Closing the lid is a separate path ("Clamshell Sleep" in `pmset -g log`).

The one switch that works is `pmset -a disablesleep 1`. It needs root, and leaving it on by accident
drains your battery in a bag. `lid-awake` wraps it with the guard rails you want.

## Features

| | |
|---|---|
| 🌙 **Lid closed, Mac awake** | Works on battery with no external display. |
| 🔑 **No password after setup** | A sudoers rule allows exactly `pmset -a disablesleep 1` and `0`, nothing else. |
| 🖤 **Goes dark when closed** | Screen and keyboard backlight dim to zero when the lid closes and come back when it opens. |
| 👀 **Peek, then decide** | Open the lid to check on your agents and it asks *Keep it on?* No answer within 60 s keeps it on. |
| 🔋 **Battery cutoff** | At 20% on battery it turns itself off, and the Mac sleeps if the lid is closed. |
| 🛟 **Can't get stuck on** | Sleep comes back if the watcher stops for any reason, and a login job restores it after a reboot. |
| ⚡ **Raycast toggle** | One keystroke: *Toggle Lid Sleep*. |

## Quick start

```bash
git clone https://github.com/vipulgupta2048/macos-lid-awake.git
cd macos-lid-awake
./install.sh          # asks for your admin password once
lid-awake on
```

Close the lid. Your agents keep running.

## Usage

```bash
lid-awake on        # keep awake with the lid closed
lid-awake off       # normal sleep again
lid-awake toggle
lid-awake status
```

### Raycast

`install.sh` writes a script command to `~/.config/raycast/scripts/toggle-lid-sleep.sh`.
Add that folder once: **Raycast Settings → Extensions → + → Add Script Directory**, then press
<kbd>⌘</kbd><kbd>⇧</kbd><kbd>G</kbd> and paste `~/.config/raycast/scripts`.

## Configuration

`~/.config/lid-awake/config` (created on install):

```bash
BATTERY_FLOOR=20      # turn off at or below this % on battery (0 = never)
ASK_ON_LID_OPEN=1     # ask whether to keep awake mode on when the lid opens
ASK_TIMEOUT=60        # seconds before the question gives up (keeps it on)
DIM_ON_LID_CLOSE=1    # darken screen and keyboard light while the lid is closed
```

Changes apply the next time you run `lid-awake on`.

## How it works

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Off
    Off --> Open: lid-awake on
    Open --> Closed: lid closes / dim screen + keyboard
    Closed --> Open: lid opens / restore brightness, ask "Keep it on?"
    Open --> Off: "Turn Off" / lid-awake off
    Closed --> Off: battery ≤ floor / sleep now
    Open --> Off: battery ≤ floor
```

`lid-awake on` disables sleep and starts a small watcher as a launchd job. While it runs it polls the lid
state (`AppleClamshellState`) and battery every 2 seconds. **Awake mode lives exactly as long as the
watcher:** whenever it exits (off, battery, crash, logout) its exit trap turns sleep back on and restores
brightness.

Brightness goes through a ~100-line Swift helper using the private `DisplayServices` and
`KeyboardBrightnessClient` APIs. It checks every method's type encoding before calling it and leaves a light
alone if the API has changed.

## What gets installed

| Path | What |
|---|---|
| `/etc/sudoers.d/lid-awake` | Lets your user run `pmset -a disablesleep 1` and `0` without a password. Validated with `visudo` first. |
| `~/.local/share/lid-awake/` | The script, the brightness helper and its source. |
| `~/.local/bin/lid-awake` | Symlink to the command. |
| `~/Library/LaunchAgents/com.local.lid-awake.login.plist` | Turns sleep back on at login if a reboot left it off. |
| `~/.config/lid-awake/config` | Your settings. |
| `~/.config/raycast/scripts/toggle-lid-sleep.sh` | The Raycast command. |

Logs go to `~/.local/state/lid-awake/lid-awake.log`.

## Security notes

- The sudoers rule matches **exact arguments**, so `sudo -n pmset` with anything else still asks for a password.
- One trade-off: any process running as you can now toggle `disablesleep` without a password. It can't do anything else with that rule.
- Nothing talks to the network, and nothing runs as root except those two `pmset` commands.

## Uninstall

```bash
~/.local/share/lid-awake/uninstall.sh
```

This removes the sudoers rule (one password prompt), the login job, the command and the Raycast script.
Your config and the files in `~/.local/share/lid-awake` stay; delete them if you like.

## Requirements

- A MacBook with Apple silicon, tested on macOS 26 (Tahoe)
- Xcode Command Line Tools for `swiftc` (`xcode-select --install`)
- Admin rights, once, for the sudoers rule

## Good to know

- **Heat:** a closed MacBook awake in a bag gets warm. Use this on a desk.
- **Not lid-related?** If your Mac sleeps with the lid *open*, that's idle sleep: `caffeinate -dims <cmd>` is enough.
- **Managed Macs:** if your organization enforces energy settings by MDM, check with IT before using this.

## Credits

The brightness approach and API checks come from [Insomnia](https://github.com/krishhgg/Insomnia) by Krish Garg
(MIT), a full menu bar app for the same problem. Try it if you want a GUI with timers and more.

## License

[MIT](LICENSE)
