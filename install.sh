#!/bin/bash
# Install Max Assistant (ACP multi-agent daemon + Omarchy shell service plugin).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$HOME/.config/omarchy/plugins/dosephjowney.max"
DAEMON_DIR="$HOME/.local/share/mac-max"

echo "==> Installing Max Assistant for Omarchy..."

# 1. Install CLI scripts
mkdir -p "$HOME/.local/bin"
install -m 755 "$REPO_DIR"/bin/mac-max-* "$HOME/.local/bin/"

# 2. Install icons & desktop entries (templated with current $HOME)
mkdir -p "$HOME/.local/share/icons/hicolor/scalable/apps" \
         "$HOME/.local/share/icons/hicolor/128x128/apps" \
         "$HOME/.local/share/icons/hicolor/48x48/apps" \
         "$HOME/.local/share/applications"

cp "$REPO_DIR/icons/mac-max.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/mac-max.svg"
cp "$REPO_DIR/icons/mac-max-128.png" "$HOME/.local/share/icons/hicolor/128x128/apps/mac-max.png"
cp "$REPO_DIR/icons/mac-max-48.png" "$HOME/.local/share/icons/hicolor/48x48/apps/mac-max.png"

sed "s|__HOME__|$HOME|g" "$REPO_DIR/desktop/org.mac.max.desktop.in" > "$HOME/.local/share/applications/org.mac.max.desktop"
sed "s|__HOME__|$HOME|g" "$REPO_DIR/desktop/org.quickshell.desktop.in" > "$HOME/.local/share/applications/org.quickshell.desktop"

update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

# 3. Install Python ACP daemon & venv via uv
mkdir -p "$DAEMON_DIR/mac_max" "$DAEMON_DIR/adapters"
cp "$REPO_DIR/daemon/pyproject.toml" "$REPO_DIR/daemon/uv.lock" "$DAEMON_DIR/"
cp "$REPO_DIR/daemon/mac_max/"*.py "$DAEMON_DIR/mac_max/"

if command -v uv >/dev/null 2>&1; then
  echo "==> Syncing Python ACP environment with uv..."
  (cd "$DAEMON_DIR" && uv sync --frozen 2>/dev/null || uv sync)
else
  echo "WARNING: 'uv' not found on PATH. Install uv and run: (cd $DAEMON_DIR && uv sync)"
fi

# 4. Install optional ACP Node adapters for Claude Code & Codex (if npm is available)
if command -v npm >/dev/null 2>&1; then
  echo "==> Installing ACP adapters for Claude Code & Codex..."
  (
    cd "$DAEMON_DIR/adapters"
    [[ -f package.json ]] || npm init -y >/dev/null
    npm install --no-audit --no-fund @agentclientprotocol/claude-agent-acp @agentclientprotocol/codex-acp
  )
else
  echo "NOTE: 'npm' not found; skipping optional claude-agent-acp / codex-acp adapters (native ACP agents like agy, opencode, kimi still work)."
fi

# 5. Install & start systemd user daemon
mkdir -p "$HOME/.config/systemd/user"
cp "$REPO_DIR/systemd/mac-max-daemon.service" "$HOME/.config/systemd/user/mac-max-daemon.service"
systemctl --user daemon-reload
systemctl --user enable --now mac-max-daemon.service

# 6. Install & enable Omarchy shell service plugin
mkdir -p "$PLUGIN_DIR"
cp "$REPO_DIR/manifest.json" "$REPO_DIR/"*.qml "$PLUGIN_DIR/"
cp -r "$REPO_DIR/bin" "$REPO_DIR/daemon" "$REPO_DIR/icons" "$REPO_DIR/desktop" "$PLUGIN_DIR/"
omarchy plugin validate "$PLUGIN_DIR"
omarchy plugin enable dosephjowney.max >/dev/null 2>&1 || true

echo "==> Restarting Omarchy shell..."
omarchy restart shell

echo ""
echo "Max Assistant is installed!"
echo "  • Click Max on your desktop to open the speech bubble"
echo "  • Run 'mac-max-chat' (or launch 'Max Assistant') for the full chat window"
echo "  • Run 'mac-max-toggle' to show/hide Max on the desktop"
