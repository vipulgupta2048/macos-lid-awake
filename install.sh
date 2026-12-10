#!/bin/bash
# One-time setup for lid-awake. Asks for your admin password once, to add
# /etc/sudoers.d/lid-awake, which allows exactly two commands without a password:
#   /usr/bin/pmset -a disablesleep 1
#   /usr/bin/pmset -a disablesleep 0
# Also installs a login job that re-enables sleep after a reboot, the
# `lid-awake` command and the Raycast script. Safe to run again.
set -euo pipefail

APP_DIR="$HOME/.local/share/lid-awake"
SUDOERS=/etc/sudoers.d/lid-awake
LOGIN_LABEL=com.local.lid-awake.login
LOGIN_PLIST="$HOME/Library/LaunchAgents/$LOGIN_LABEL.plist"
RAYCAST_DIR="$HOME/.config/raycast/scripts"
CONFIG="$HOME/.config/lid-awake/config"

# 0. Copy files into place when run from a git checkout
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$APP_DIR"
if [ "$SRC_DIR" != "$APP_DIR" ]; then
  # copy then rename: never overwrite a script a running watcher is reading
  for f in lid-awake lid-helper.swift install.sh uninstall.sh; do
    cp "$SRC_DIR/$f" "$APP_DIR/.$f.new" && mv -f "$APP_DIR/.$f.new" "$APP_DIR/$f"
  done
fi
cd "$APP_DIR"

# 1. Helper for brightness and heat (needs the Xcode Command Line Tools: xcode-select --install)
if [ ! -x lid-helper ] || [ lid-helper.swift -nt lid-helper ]; then
  swiftc -O -o lid-helper lid-helper.swift
fi
rm -f brightness brightness.swift   # older versions
chmod 755 lid-awake lid-helper

# 2. sudoers rule (skipped if already in place)
if sudo -n -l /usr/bin/pmset -a disablesleep 1 >/dev/null 2>&1 \
   && sudo -n -l /usr/bin/pmset -a disablesleep 0 >/dev/null 2>&1; then
  echo "sudoers rule already allows pmset disablesleep"
else
  tmp=$(mktemp)
  cat > "$tmp" <<EOF
# lid-awake: switch lid-close sleep without a password. Only these two commands.
$USER ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1
$USER ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0
EOF
  /usr/bin/osascript -e "do shell script \"/usr/sbin/visudo -cf '$tmp' && /usr/bin/install -m 0440 -o root -g wheel '$tmp' $SUDOERS\" with administrator privileges" \
    || { rm -f "$tmp"; echo "Not installed (cancelled or failed validation)"; exit 1; }
  rm -f "$tmp"
  sudo -n -l /usr/bin/pmset -a disablesleep 0 >/dev/null 2>&1 \
    || { echo "Rule written but sudo still asks for a password; check $SUDOERS"; exit 1; }
  echo "sudoers rule installed: $SUDOERS"
fi

# 3. Login job: re-enable sleep after a reboot
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$LOGIN_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LOGIN_LABEL</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$APP_DIR/lid-awake</string><string>__login_reset</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF
launchctl bootout "gui/$(id -u)/$LOGIN_LABEL" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$LOGIN_PLIST"
echo "login reset job installed"

# 4. Command, config, Raycast
mkdir -p "$HOME/.local/bin" "$(dirname "$CONFIG")" "$RAYCAST_DIR"
ln -sf "$APP_DIR/lid-awake" "$HOME/.local/bin/lid-awake"
[ -f "$CONFIG" ] || cat > "$CONFIG" <<'EOF'
# lid-awake settings (see the README for all of them)
BATTERY_FLOOR=20      # turn off at or below this % on battery (0 = never)
ASK_ON_LID_OPEN=1     # manual mode: ask whether to keep awake mode on when the lid opens
ASK_TIMEOUT=60        # seconds before the question gives up (keeps it on)
DIM_ON_LID_CLOSE=1    # darken screen and keyboard light while the lid is closed
HEAT_GUARD=1          # warn when the Mac runs hot, turn off when it is critical
IDLE_GRACE=300        # auto mode: seconds with no agent working before the Mac may sleep
AGENTS_EXTRA=""       # more agent or orchestrator process names, space separated
EOF

# Raycast script commands
raycast() { # file title icon description mode command [arg-placeholder] [refresh]
  {
    echo '#!/bin/bash'
    echo
    echo '# @raycast.schemaVersion 1'
    echo "# @raycast.title $2"
    echo "# @raycast.mode $5"
    [ -n "${8:-}" ] && echo "# @raycast.refreshTime $8"
    echo "# @raycast.icon $3"
    echo '# @raycast.packageName Lid Awake'
    echo "# @raycast.description $4"
    [ -n "${7:-}" ] && echo "# @raycast.argument1 { \"type\": \"text\", \"placeholder\": \"$7\", \"optional\": true }"
    echo
    echo "exec \"$APP_DIR/lid-awake\" $6"
  } > "$RAYCAST_DIR/$1"
  chmod 755 "$RAYCAST_DIR/$1"
}
raycast toggle-lid-sleep.sh "Toggle Lid Sleep" "☕️" "Keep the Mac running with the lid closed, optionally for a while (2h, 90m)." compact 'toggle "${1:-}"' "for how long? (2h)"
raycast lid-awake-agents.sh "Lid Awake for Agents" "🤖" "Stay awake only while AI agents (Claude Code, Codex, Command Code…) are working." compact 'toggle-auto "${1:-}"' "for at most? (8h)"
raycast lid-awake-status.sh "Lid Awake Status" "🌙" "Shows whether Lid Awake is on, which agents are working and time left." inline status "" 1m

echo "done: run 'lid-awake on' or 'lid-awake auto', or use Raycast (add $RAYCAST_DIR as a script directory once)"
