#!/bin/bash
# Uninstall Max Assistant cleanly (preserves your conversation history DB by default).
set -euo pipefail

echo "==> Uninstalling Max Assistant..."

systemctl --user disable --now mac-max-daemon.service 2>/dev/null || true
rm -f "$HOME/.config/systemd/user/mac-max-daemon.service"
systemctl --user daemon-reload 2>/dev/null || true

omarchy plugin disable dosephjowney.max >/dev/null 2>&1 || true
rm -rf "$HOME/.config/omarchy/plugins/dosephjowney.max"

rm -f "$HOME/.local/bin/mac-max-daemon" \
      "$HOME/.local/bin/mac-max-chat" \
      "$HOME/.local/bin/mac-max-sense" \
      "$HOME/.local/bin/mac-max-toggle" \
      "$HOME/.local/bin/mac-max-ask"

rm -f "$HOME/.local/share/applications/org.mac.max.desktop" \
      "$HOME/.local/share/applications/org.quickshell.desktop" \
      "$HOME/.local/share/icons/hicolor/scalable/apps/mac-max.svg" \
      "$HOME/.local/share/icons/hicolor/128x128/apps/mac-max.png" \
      "$HOME/.local/share/icons/hicolor/48x48/apps/mac-max.png"

rm -rf "$HOME/.local/share/mac-max"

update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
omarchy restart shell 2>/dev/null || true

echo "Max Assistant uninstalled."
echo "Note: Conversation history was preserved at ~/.local/state/omarchy/mac-max/ (delete manually if desired)."
