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
RAYCAST="$HOME/.config/raycast/scripts/toggle-lid-sleep.sh"
CONFIG="$HOME/.config/lid-awake/config"

# 0. Copy files into place when run from a git checkout
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$APP_DIR"
if [ "$SRC_DIR" != "$APP_DIR" ]; then
  # copy then rename: never overwrite a script a running watcher is reading
  for f in lid-awake brightness.swift install.sh uninstall.sh; do
    cp "$SRC_DIR/$f" "$APP_DIR/.$f.new" && mv -f "$APP_DIR/.$f.new" "$APP_DIR/$f"
  done
fi
cd "$APP_DIR"

# 1. Brightness helper (needs the Xcode Command Line Tools: xcode-select --install)
if [ ! -x brightness ] || [ brightness.swift -nt brightness ]; then
  swiftc -O -o brightness brightness.swift
fi
chmod 755 lid-awake brightness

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
mkdir -p "$HOME/.local/bin" "$(dirname "$CONFIG")" "$(dirname "$RAYCAST")"
ln -sf "$APP_DIR/lid-awake" "$HOME/.local/bin/lid-awake"
[ -f "$CONFIG" ] || cat > "$CONFIG" <<'EOF'
# lid-awake settings
BATTERY_FLOOR=20      # turn off at or below this % on battery (0 = never)
ASK_ON_LID_OPEN=1     # ask whether to keep awake mode on when the lid opens
ASK_TIMEOUT=60        # seconds before the question gives up (keeps it on)
DIM_ON_LID_CLOSE=1    # darken screen and keyboard light while the lid is closed
EOF
cat > "$RAYCAST" <<EOF
#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Toggle Lid Sleep
# @raycast.mode compact

# Optional parameters:
# @raycast.icon ☕️
# @raycast.packageName System
# @raycast.description Keep the Mac (and Claude) running with the lid closed, or restore normal sleep.

exec "$APP_DIR/lid-awake" toggle
EOF
chmod 755 "$RAYCAST"
echo "done: run 'lid-awake on' or use Raycast 'Toggle Lid Sleep'"
