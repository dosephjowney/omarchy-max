# Max Assistant for Omarchy

A classic Macintosh Plus desktop companion and full multi-agent **Agent Client Protocol (ACP)** desktop chat UI for [Omarchy](https://omarchy.org/).

![Max Assistant Preview](preview.png)

Max roams your Hyprland desktop, hops onto your dock and floating window titlebars, floats down with a Mary Poppins umbrella or parachute, reacts with live CRT animations to your agent's tool calls, dies of Oregon Trail dysentery when a command crashes, and expands seamlessly from a modern readable speech bubble into a full resizable chat window.

## Highlights

- **Multi-Agent ACP Backend (`mac-max-daemon`)**:
  - Built on the official **`agent-client-protocol`** Python SDK — no brittle per-CLI flag scraping.
  - Supports **`agy`**, **`claude`**, **`codex`**, **`opencode`**, and **`kimi`** with full streaming, live collapsible tool-call cards, and concurrent background conversations.
  - Reuses `omarchy-default-agent`, `omarchy-agent-account-home`, and `omarchy-agent` (for Terminal handoff).
  - Unified SQLite conversation store with search, pin, rename, archive, workspace grouping, and **native terminal session import**.
- **Hybrid UI (Speech Bubble + Full Desktop Window)**:
  - Click Max for a sleek warm-cream speech bubble with selectable **Inter** typography, Markdown, syntax-highlighted code blocks with Copy buttons, drag-and-drop / `Ctrl+V` image attachments, Plan mode, and Superwhisper voice dictation.
  - Click `⤢` (or run `mac-max-chat`) to expand seamlessly into a full resizable Hyprland window with full sidebar management, model & reasoning effort selectors, workspace picker + **Follow Active Window CWD**, `/` slash & skills autocomplete, and **Approve & Execute** Plan mode flow.
- **Alive Desktop Companion**:
  - 4-tier shuffle-bag & cooldown animation director (~55% calm breathing room, everyday CRT gags, showstoppers, and ultra-rare Easter eggs).
  - Live tool-reactive CRT animations (`read`/`search` magnifying glass, `execute` green terminal, `edit` code drafting, Plan blueprint, Oregon Trail `R.I.P MAX` tombstone on error).
  - Wile E. Coyote delayed fall (`YIKES!`) when you close a floating window under Max, plus 4 float-down descent contraptions (Rainbow Umbrella, Parachute, Hang Glider, Super-Mac Cape).
  - Works on **any Omarchy theme** (and pairs with `omarchy-mac-os-8` for full Mac OS 8 Platinum styling & classic sound effects).

## Requirements

- [Omarchy](https://omarchy.org/) (Hyprland + Quickshell)
- `uv` (Python environment manager) and at least one ACP agent (`agy`, `claude`, `codex`, `opencode`, or `kimi`)
- Optional: `npm` (for `claude-agent-acp` & `codex-acp` adapters), `superwhisper` (voice dictation), `zenity` (native folder browser), `wl-paste`/`wl-copy` (clipboard images & copy)

## Install

### Option 1 — One-command Omarchy Plugin install (Recommended)

```bash
omarchy plugin add https://github.com/dosephjowney/omarchy-max.git --enable
```

`Service.qml` automatically bootstraps the bundled ACP Python daemon (`uv`), installs Max's dock icon, and brings Max onto your desktop on first load (`agy`, `opencode`, and `kimi` work natively).

To also enable **`claude`** and **`codex`** ACP adapters explicitly:

```bash
mkdir -p ~/.local/share/mac-max/adapters && cd ~/.local/share/mac-max/adapters
npm init -y && npm install @agentclientprotocol/claude-agent-acp @agentclientprotocol/codex-acp
```

### Option 2 — Full manual install (includes `systemd --user` service)

```bash
git clone https://github.com/dosephjowney/omarchy-max.git
cd omarchy-max
./install.sh
```

### Forking & Publishing to `plugins.omarchy.org`
- Update `"id"` and `"author"` in `manifest.json` (e.g. `"<your-github-user>.max"`).
- Validate locally with `omarchy plugin validate .` before submitting to [plugins.omarchy.org](https://plugins.omarchy.org).

## Usage

- **Click Max** on the desktop to open/close his speech bubble
- **Right-click Max** for quick actions, flights, dances, CRT gags, Easter eggs, and float-down modes
- **`mac-max-chat`** (or **Max Assistant** in the app launcher) to open/focus the full chat window
- **`mac-max-toggle`** to show or hide Max on the desktop
- **Keyboard shortcuts inside the full chat window**:
  - `Ctrl+N` new chat · `Ctrl+K` search · `Ctrl+L` focus input · `Ctrl+B` toggle sidebar · `Ctrl+Shift+P` toggle Plan mode · `Ctrl+M` toggle Superwhisper voice · `Esc` close popover / stop active run

## Uninstall

```bash
./uninstall.sh
```

## License

MIT
