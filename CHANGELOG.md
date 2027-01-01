# Changelog

All notable changes to **Max Assistant** (`dosephjowney.max`) are documented in this file.

## [1.1.1] - 2027-01-01

### Fixed & Improved
- **Glitch-Free Grab & Throw (`MaxAssistant.qml`)**: Reverted dynamic Wayland layer-shell surface resizing (`184×204` ↔ full-screen) that caused mid-drag coordinate jumps and 1–2 frame screen-edge flashes on Hyprland, restoring smooth 1:1 grab, drag, and toss physics.
- **Idle Dirty-Check Paint Skipping (`MaxAssistant.qml`)**: Kept CPU/GPU usage low without surface resizing by skipping `Canvas.requestPaint()` completely (`0fps`) whenever Max is stationary/calm and neither blinking, moving, nor shifting gaze, while tuning thinking CRT ticks to `~7fps` and keeping active motion/blinks/gags at `~24fps`.

## [1.1.0] - 2026-12-29

### Performance & Efficiency
- **Compact Layer-Shell Overlay (`MaxAssistant.qml`)**: Shrank Max's Wayland layer-shell overlay from a full-screen surface to a compact `184×204` surface matching the canvas bounds, expanding full-screen only during active drag/toss gestures.
- **3-Tier Adaptive Animation Frame Rate (`MaxAssistant.qml`)**: Switched from a fixed 30fps loop to adaptive intervals (`~24fps` during active motion/gags, `~12fps` while thinking, `~8fps` when calm/idle) driven by real elapsed `dt` so physics, Pong, drag tilt, and eye-tracking feel identical at far lower CPU/GPU cost.
- **Eliminated 60fps Sidebar Repaints (`MaxChatWindow.qml`)**: Replaced per-row `SequentialAnimation` loops on running thread dots with a single shared `~2Hz` timer gated on `win.visible && win.anyThreadRunning`, and gated auto-scroll triggers on window visibility.
- **Delta Coalescing & Virtualized History (`MaxClient.qml`, `MaxChatWindow.qml`, `MaxAssistant.qml`, `acp_runner.py`)**:
  - Coalesced high-frequency streaming `message_delta` and `thought_delta` bursts in `MaxClient.qml` (`75ms` timer, immediate flush on `tool_call` / `turn_done`), paired with server-side delta throttling.
  - Split settled `messages` from the active `liveMessage` and switched `MaxChatWindow.qml` to a virtualized `ListView` + lightweight live footer, while gating `MaxAssistant.qml` bubble delegates on `balloonOpen`.
- **Direct Hyprland IPC Sensing (`bin/mac-max-sense`)**: Queried the Hyprland IPC Unix socket directly (`j/layers`, `j/activeworkspace`, `j/clients`, with `hyprctl` fallback) and read `~/.config/omarchy/defaults/agent` directly instead of forking 4 subprocesses per poll; relaxed cursor (`250ms` near / `650ms` away) and desktop-sense (`1000ms` perched / `4000ms` idle) intervals.

### Reliability, Security & Packaging
- **Authenticated User-Restricted Transport (`server.py`, `MaxClient.qml`, `bin/mac-max-chat`)**: Replaced unauthenticated TCP `127.0.0.1:47821` with a user-restricted Unix domain socket (`$XDG_RUNTIME_DIR/mac-max/daemon.sock`, `0700` dir / `0600` socket) and mandatory per-session `Authorization: Bearer <token>` middleware (`hmac.compare_digest`, `0600` token/curl config) on every route.
- **Bounded Buffering, Deadlines & Paginated History (`MaxClient.qml`, `server.py`, `db.py`, `MaxChatWindow.qml`)**: Enforced byte caps before buffering/parsing (`512 KiB` finite requests, `256 KiB` streamed event lines), added request deadlines/cancellation that preserve the last valid view, and added cursor pagination (`Load older messages`) with a `384 KiB` per-page budget.
- **Explicit Pinned Setup (`install.sh`, `bin/mac-max-ensure`, `daemon/adapters/`)**: Removed automatic startup package downloads from `bin/mac-max-ensure`, pinned Python (`daemon/uv.lock` via `uv sync --frozen`) and optional Node ACP adapters (`daemon/adapters/package-lock.json` via `install.sh --with-node-adapters` / `npm ci --ignore-scripts`).
- **Classic Mac OS 8 Speech Bubble Aesthetic (`MaxAssistant.qml`)**: Locked Max's popup speech bubble to the warm Office 98 paper palette (`#fdf9d6`) with beveled Platinum controls regardless of system dark mode, and fixed a QML `usedbeforedeclared` warning for `dCape`.

## [1.0.0] - 2026-12-29

### Initial Community Release
- Multi-agent ACP Python daemon (`mac-max-daemon`) supporting `agy`, `claude`, `codex`, `opencode`, and `kimi` with streaming responses, tool-call cards, Plan mode (`Approve & Execute`), native terminal session import, drag-and-drop / clipboard image attachments, and Superwhisper voice integration.
- Hybrid Mac OS 8 desktop companion (`MaxAssistant.qml`) and full resizable chat window (`MaxChatWindow.qml`) with 4-tier anti-repetition gag director, live tool-reactive CRT animations, Oregon Trail dysentery error screen, Wile E. Coyote delayed titlebar fall, and 4 float-down descent contraptions.
