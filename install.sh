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

# 4. Command and config
mkdir -p "$HOME/.local/bin" "$(dirname "$CONFIG")"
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

# 5. Raycast extension (commands + menu bar), if Raycast and npm are here
rm -f "$RAYCAST_DIR/"{toggle-lid-sleep,lid-awake-agents,lid-awake-status}.sh   # older script commands
if [ -d "$SRC_DIR/raycast" ] && [ -d /Applications/Raycast.app ] && command -v npm >/dev/null; then
  if [ "$SRC_DIR" != "$APP_DIR" ]; then
    rm -rf "$APP_DIR/raycast.new"
    mkdir -p "$APP_DIR/raycast.new"
    (cd "$SRC_DIR/raycast" && tar --exclude node_modules -cf - .) | (cd "$APP_DIR/raycast.new" && tar -xf -)
    rm -rf "$APP_DIR/raycast"; mv "$APP_DIR/raycast.new" "$APP_DIR/raycast"
  fi
  echo "installing the Raycast extension…"
  if (cd "$APP_DIR/raycast" && npm install --no-audit --no-fund --silent >/dev/null 2>&1); then
    devlog=$(mktemp)
    (cd "$APP_DIR/raycast" && exec npx ray develop -I > "$devlog" 2>&1) &
    devpid=$!
    for _ in $(seq 1 120); do grep -qE '^ready|error' "$devlog" && break; sleep 1; done
    pkill -f "ray develop -I" 2>/dev/null; kill "$devpid" 2>/dev/null; wait "$devpid" 2>/dev/null
    if grep -q '^ready' "$devlog"; then
      echo "Raycast extension installed: search 'Lid Awake' in Raycast"
    else
      echo "Raycast extension not installed (see $devlog)"
    fi
  else
    echo "Raycast extension skipped: npm install failed"
  fi
fi

echo "done: run 'lid-awake auto' or 'lid-awake on', or search 'Lid Awake' in Raycast"
