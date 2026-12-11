#!/bin/bash
# Removes lid-awake: turns awake mode off, removes the login job, the command,
# the Raycast script and the sudoers rule (asks for your admin password once).
# Keeps ~/.local/share/lid-awake and ~/.config/lid-awake; delete them yourself if wanted.
set -u
APP_DIR="$HOME/.local/share/lid-awake"
"$APP_DIR/lid-awake" off
launchctl bootout "gui/$(id -u)/com.local.lid-awake.login" >/dev/null 2>&1
rm -f "$HOME/Library/LaunchAgents/com.local.lid-awake.login.plist" \
      "$HOME/.local/bin/lid-awake" \
      "$HOME/.config/raycast/scripts/"{toggle-lid-sleep,lid-awake-agents,lid-awake-status}.sh
rm -rf "$HOME/.config/raycast/extensions/lid-awake"   # the Raycast extension
if [ -e /etc/sudoers.d/lid-awake ]; then
  /usr/bin/osascript -e 'do shell script "/bin/rm -f /etc/sudoers.d/lid-awake" with administrator privileges' >/dev/null \
    && echo "sudoers rule removed" || echo "sudoers rule NOT removed (cancelled)"
fi
echo "lid-awake uninstalled"
