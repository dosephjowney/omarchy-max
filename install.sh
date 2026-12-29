#!/bin/bash
# Explicit setup for Max Assistant (pinned Python ACP daemon + optional pinned Node ACP adapters).
# Pass --with-node-adapters to also install pinned Claude Code & Codex ACP adapters via npm ci.
set -euo pipefail

WITH_NODE_ADAPTERS=0
for arg in "$@"; do
  case "$arg" in
    --with-node-adapters) WITH_NODE_ADAPTERS=1 ;;
    -h|--help)
      echo "Usage: $0 [--with-node-adapters]"
      echo "  --with-node-adapters  Install pinned @agentclientprotocol/claude-agent-acp and codex-acp via npm ci"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$HOME/.config/omarchy/plugins/dosephjowney.max"
DAEMON_DIR="$HOME/.local/share/mac-max"

echo "==> Installing Max Assistant for Omarchy..."

# 1. Install CLI scripts
mkdir -p "$HOME/.local/bin"
install -m 755 "$REPO_DIR"/bin/mac-max-* "$HOME/.local/bin/"

# 2. Install icons & launcher entry (never overwrites existing org.quickshell.desktop)
mkdir -p "$HOME/.local/share/icons/hicolor/scalable/apps" \
         "$HOME/.local/share/icons/hicolor/128x128/apps" \
         "$HOME/.local/share/icons/hicolor/48x48/apps" \
         "$HOME/.local/share/applications"

cp "$REPO_DIR/icons/mac-max.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/mac-max.svg"
cp "$REPO_DIR/icons/mac-max-128.png" "$HOME/.local/share/icons/hicolor/128x128/apps/mac-max.png"
cp "$REPO_DIR/icons/mac-max-48.png" "$HOME/.local/share/icons/hicolor/48x48/apps/mac-max.png"

sed "s|__HOME__|$HOME|g" "$REPO_DIR/desktop/org.mac.max.desktop.in" > "$HOME/.local/share/applications/org.mac.max.desktop"

update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor" 2>/dev/null || true

# 3. Install Python ACP daemon & pinned venv via uv sync --frozen
mkdir -p "$DAEMON_DIR/mac_max" "$DAEMON_DIR/adapters"
cp "$REPO_DIR/daemon/pyproject.toml" "$REPO_DIR/daemon/uv.lock" "$DAEMON_DIR/"
cp "$REPO_DIR/daemon/mac_max/"*.py "$DAEMON_DIR/mac_max/"

if command -v uv >/dev/null 2>&1; then
  echo "==> Syncing pinned Python ACP environment with uv (--frozen)..."
  (cd "$DAEMON_DIR" && uv sync --frozen)
else
  echo "ERROR: 'uv' not found on PATH. Install uv and re-run ./install.sh." >&2
  exit 1
fi

# 4. Optional pinned Node ACP adapters for Claude Code & Codex (opt-in only)
cp "$REPO_DIR/daemon/adapters/package.json" "$REPO_DIR/daemon/adapters/package-lock.json" "$DAEMON_DIR/adapters/"
if [[ "$WITH_NODE_ADAPTERS" -eq 1 ]]; then
  if command -v npm >/dev/null 2>&1; then
    echo "==> Installing pinned ACP adapters for Claude Code & Codex (npm ci --ignore-scripts)..."
    (cd "$DAEMON_DIR/adapters" && npm ci --ignore-scripts --no-audit --no-fund)
  else
    echo "ERROR: --with-node-adapters requested, but 'npm' was not found on PATH." >&2
    exit 1
  fi
else
  echo "==> Skipping optional Node ACP adapters (re-run with --with-node-adapters for Claude/Codex)."
fi

# 5. Install & start systemd user daemon (binds user-restricted 0600 Unix socket with Bearer auth)
mkdir -p "$HOME/.config/systemd/user"
cp "$REPO_DIR/systemd/mac-max-daemon.service" "$HOME/.config/systemd/user/mac-max-daemon.service"
systemctl --user daemon-reload
systemctl --user enable mac-max-daemon.service
systemctl --user restart mac-max-daemon.service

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
