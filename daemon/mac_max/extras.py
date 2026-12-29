"""M3 desktop helpers: skills scanner, active-window CWD, workspace picker,
clipboard/file attachments, and Superwhisper voice integration.
"""
from __future__ import annotations

import asyncio
import glob
import json
import mimetypes
import os
import re
import subprocess
import urllib.parse
import uuid
from typing import Any

from .db import DB_DIR

ATTACH_DIR = os.path.join(DB_DIR, "attachments")

_TERMINAL_CLASSES = {
    "alacritty",
    "com.mitchellh.ghostty",
    "ghostty",
    "kitty",
    "foot",
    "org.wezfurlong.wezterm",
    "org.omarchy.agent",
    "xdg-terminal-exec",
}


def discover_local_commands() -> list[dict[str, str]]:
    cmds: list[dict[str, str]] = [
        {"name": "plan", "description": "Toggle Plan mode for this chat", "source": "max"},
        {"name": "new", "description": "Start a new conversation", "source": "max"},
        {"name": "terminal", "description": "Open this conversation in Terminal", "source": "max"},
        {"name": "clear", "description": "Clear the speech balloon", "source": "max"},
    ]
    seen = {c["name"] for c in cmds}

    skill_globs = [
        os.path.expanduser("~/.gemini/config/skills/*/SKILL.md"),
        os.path.expanduser("~/.agents/skills/*/SKILL.md"),
        os.path.expanduser("~/.gemini/antigravity-cli/builtin/skills/*/SKILL.md"),
        os.path.expanduser("~/.claude/skills/*/SKILL.md"),
    ]
    for pattern in skill_globs:
        for path in sorted(glob.glob(pattern)):
            name, desc = _parse_frontmatter(path)
            if not name:
                name = os.path.basename(os.path.dirname(path))
            if name and name not in seen:
                seen.add(name)
                cmds.append({"name": name, "description": desc[:110], "source": "skill"})

    cmd_globs = [
        os.path.expanduser("~/.claude/commands/*.md"),
        os.path.expanduser("~/.gemini/antigravity-cli/commands/*.md"),
    ]
    for pattern in cmd_globs:
        for path in sorted(glob.glob(pattern)):
            name = os.path.splitext(os.path.basename(path))[0]
            _, desc = _parse_frontmatter(path)
            if name and name not in seen:
                seen.add(name)
                cmds.append({"name": name, "description": desc[:110] or "Custom command", "source": "command"})

    return cmds


def _parse_frontmatter(path: str) -> tuple[str, str]:
    name = ""
    desc = ""
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            head = f.read(1600)
    except OSError:
        return "", ""
    m = re.match(r"^---\s*\n(.*?)\n---", head, re.DOTALL)
    if m:
        block = m.group(1)
        nm = re.search(r"^name:\s*(.+)$", block, re.MULTILINE)
        if nm:
            name = nm.group(1).strip().strip("'\"")
        dm = re.search(r"^description:\s*>?\s*\n?\s*(.+)$", block, re.MULTILINE)
        if dm:
            desc = dm.group(1).strip().strip("'\"")
    return name, desc


def _deepest_child_cwd(pid: int) -> str:
    """Walk child processes (e.g. terminal -> bash/zsh -> nvim) to get live CWD."""
    best = ""
    try:
        best = os.readlink(f"/proc/{pid}/cwd")
    except OSError:
        pass

    queue = [pid]
    visited = {pid}
    while queue:
        cur = queue.pop(0)
        try:
            children_path = f"/proc/{cur}/task/{cur}/children"
            with open(children_path, "r") as f:
                child_pids = [int(x) for x in f.read().split() if x.isdigit()]
        except OSError:
            child_pids = []
        for cp in child_pids:
            if cp in visited:
                continue
            visited.add(cp)
            queue.append(cp)
            try:
                cwd = os.readlink(f"/proc/{cp}/cwd")
                if os.path.isdir(cwd):
                    best = cwd
            except OSError:
                pass
    return best if os.path.isdir(best) else ""


def get_active_window_cwd() -> str:
    """Resolve the active focused window's working directory (skipping Max itself)."""
    try:
        aw = json.loads(
            subprocess.check_output(
                ["hyprctl", "activewindow", "-j"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.2,
            )
        )
    except Exception:
        return ""
    if not isinstance(aw, dict):
        return ""
    title = str(aw.get("title") or "")
    if title.startswith("Max —"):
        # Check most recently focused non-Max window instead
        try:
            clients = json.loads(
                subprocess.check_output(
                    ["hyprctl", "clients", "-j"],
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=1.2,
                )
            )
            candidates = [
                c
                for c in clients
                if c.get("mapped")
                and not c.get("hidden")
                and not str(c.get("title") or "").startswith("Max —")
                and int(c.get("pid") or 0) > 0
            ]
            candidates.sort(key=lambda c: int(c.get("focusHistoryID", 9999)))
            if candidates:
                aw = candidates[0]
            else:
                return ""
        except Exception:
            return ""

    pid = int(aw.get("pid") or 0)
    if pid <= 0:
        return ""
    cwd = _deepest_child_cwd(pid)
    home = os.path.expanduser("~")
    # Ignore unhelpful system root cwds
    if cwd and cwd not in ("/", "/usr", "/tmp"):
        return cwd
    return home if os.path.isdir(home) else ""


def list_quick_workspaces(recent: list[str] | None = None) -> list[str]:
    home = os.path.expanduser("~")
    candidates: list[str] = []
    for p in (recent or []):
        if p and os.path.isdir(p) and p not in candidates:
            candidates.append(p)
    for base in (os.path.join(home, "Work"), os.path.join(home, "Projects"), home):
        if os.path.isdir(base) and base not in candidates:
            candidates.append(base)
    for parent in (os.path.join(home, "Work"), os.path.join(home, "Projects")):
        if not os.path.isdir(parent):
            continue
        try:
            for entry in sorted(os.scandir(parent), key=lambda e: e.name.lower()):
                if entry.is_dir() and not entry.name.startswith("."):
                    if entry.path not in candidates:
                        candidates.append(entry.path)
        except OSError:
            pass
    return candidates[:24]


async def browse_folder_dialog(start_dir: str) -> str:
    d = start_dir if os.path.isdir(start_dir) else os.path.expanduser("~")
    cmd = ["zenity", "--file-selection", "--directory", "--title=Choose Workspace for Max", f"--filename={d}/"]
    try:
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
        )
        out, _ = await proc.communicate()
        if proc.returncode == 0:
            picked = out.decode("utf-8", errors="replace").strip()
            if picked and os.path.isdir(picked):
                return picked
    except Exception:
        pass
    return ""


def register_attachment(raw_path: str) -> dict[str, Any] | None:
    p = (raw_path or "").strip()
    if p.startswith("file://"):
        parsed = urllib.parse.urlparse(p)
        p = urllib.parse.unquote(parsed.path)
    p = os.path.expanduser(p)
    if not os.path.isfile(p):
        return None
    mime, _ = mimetypes.guess_type(p)
    mime = mime or "application/octet-stream"
    try:
        size = os.path.getsize(p)
    except OSError:
        size = 0
    return {
        "id": uuid.uuid4().hex[:10],
        "path": os.path.abspath(p),
        "name": os.path.basename(p),
        "mime_type": mime,
        "is_image": mime.startswith("image/"),
        "size": size,
    }


async def paste_clipboard_image() -> dict[str, Any] | None:
    try:
        proc = await asyncio.create_subprocess_exec(
            "wl-paste",
            "--list-types",
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
        )
        out, _ = await proc.communicate()
        types = [t.strip() for t in out.decode("utf-8", errors="replace").splitlines() if t.strip()]
    except Exception:
        return None

    chosen_mime = ""
    ext = ".png"
    for cand, cext in (("image/png", ".png"), ("image/jpeg", ".jpg"), ("image/webp", ".webp")):
        if cand in types:
            chosen_mime = cand
            ext = cext
            break
    if not chosen_mime:
        return None

    try:
        proc2 = await asyncio.create_subprocess_exec(
            "wl-paste",
            "--no-newline",
            "--type",
            chosen_mime,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
        )
        img_bytes, _ = await proc2.communicate()
        if proc2.returncode != 0 or not img_bytes:
            return None
    except Exception:
        return None

    os.makedirs(ATTACH_DIR, exist_ok=True)
    fname = f"paste-{uuid.uuid4().hex[:8]}{ext}"
    fpath = os.path.join(ATTACH_DIR, fname)
    with open(fpath, "wb") as f:
        f.write(img_bytes)
    return {
        "id": uuid.uuid4().hex[:10],
        "path": fpath,
        "name": fname,
        "mime_type": chosen_mime,
        "is_image": True,
        "size": len(img_bytes),
    }


async def _run_superwhisper(*args: str, timeout: float = 5.0) -> tuple[int, str]:
    try:
        proc = await asyncio.create_subprocess_exec(
            "superwhisper",
            *args,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
        )
        out, err = await asyncio.wait_for(proc.communicate(), timeout=timeout)
        txt = (out or b"").decode("utf-8", errors="replace").strip()
        if not txt and err:
            txt = err.decode("utf-8", errors="replace").strip()
        return proc.returncode or 0, txt
    except Exception as exc:
        return 1, str(exc)


async def voice_status() -> dict[str, Any]:
    code, raw = await _run_superwhisper("status", timeout=3.0)
    if code != 0:
        return {"available": False, "phase": "unavailable", "error": raw}
    try:
        obj = json.loads(raw)
        return {
            "available": True,
            "ready": bool(obj.get("ready", True)),
            "phase": str(obj.get("phase") or "idle"),
            "session_id": obj.get("session_id", 0),
        }
    except Exception:
        return {"available": True, "ready": True, "phase": "idle"}


async def voice_start() -> dict[str, Any]:
    code, raw = await _run_superwhisper("start", timeout=4.0)
    st = await voice_status()
    st["ok"] = (code == 0)
    if code != 0:
        st["error"] = raw
    return st


async def voice_stop_and_read() -> dict[str, Any]:
    before_code, before_raw = await _run_superwhisper("read", timeout=3.0)
    before_txt = _extract_sw_text(before_raw) if before_code == 0 else ""

    code, raw = await _run_superwhisper("stop", timeout=5.0)
    if code != 0:
        return {"ok": False, "text": "", "error": raw}

    # Wait up to 15s for transcription to finish and phase to return to idle
    text = ""
    for _ in range(50):
        await asyncio.sleep(0.3)
        st = await voice_status()
        phase = st.get("phase", "idle")
        if phase == "idle":
            rc, rraw = await _run_superwhisper("read", timeout=3.0)
            if rc == 0:
                candidate = _extract_sw_text(rraw)
                if candidate and candidate != before_txt:
                    text = candidate
                    break
                if candidate and not text:
                    text = candidate
            break
    return {"ok": True, "text": text}


def _extract_sw_text(raw: str) -> str:
    s = (raw or "").strip()
    if not s:
        return ""
    try:
        obj = json.loads(s)
        if isinstance(obj, dict):
            for key in ("text", "result", "transcript", "formattedText", "content"):
                if isinstance(obj.get(key), str) and obj[key].strip():
                    return obj[key].strip()
        elif isinstance(obj, str):
            return obj.strip()
    except Exception:
        pass
    return s
