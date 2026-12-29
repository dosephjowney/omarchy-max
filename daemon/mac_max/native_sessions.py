"""Scanner and importer for native agent sessions (agy, claude, codex, opencode, kimi)."""
from __future__ import annotations

import glob
import json
import os
import re
import sqlite3
import subprocess
from typing import Any

from .acp_runner import get_default_workspace

_USER_REQ_RE = re.compile(r"<USER_REQUEST>\s*(.*?)\s*</USER_REQUEST>", re.DOTALL)


def _account_home(agent: str, default_dir: str) -> str:
    try:
        out = subprocess.check_output(
            ["omarchy-agent-account-home", agent],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
        ).strip()
        if out and os.path.isdir(out):
            return out
    except Exception:
        pass
    return os.path.expanduser(default_dir)


def _clean_title(text: str, fallback: str = "Untitled Session") -> str:
    line = (text or "").strip().splitlines()[0] if (text or "").strip() else ""
    line = re.sub(r"\s+", " ", line).strip()
    if not line:
        return fallback
    return line[:64] + ("…" if len(line) > 64 else "")


def _extract_agy_user_text(raw: str) -> str:
    m = _USER_REQ_RE.search(raw or "")
    if m:
        return m.group(1).strip()
    return (raw or "").strip()


def _parse_agy_transcript(path: str, max_msgs: int = 60) -> tuple[str, str, list[dict[str, str]]]:
    msgs: list[dict[str, str]] = []
    title = ""
    workspace = get_default_workspace()
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                t = obj.get("type", "")
                if t == "USER_INPUT":
                    txt = _extract_agy_user_text(str(obj.get("content", "")))
                    if txt:
                        if not title:
                            title = _clean_title(txt)
                        msgs.append({"role": "user", "content_md": txt})
                elif t == "PLANNER_RESPONSE":
                    txt = str(obj.get("content", "") or "").strip()
                    if txt:
                        msgs.append({"role": "assistant", "content_md": txt})
    except OSError:
        pass
    return title or "Antigravity Session", workspace, msgs[-max_msgs:]


def _scan_agy() -> list[dict[str, Any]]:
    root = os.path.expanduser("~/.gemini/antigravity-cli/brain")
    if not os.path.isdir(root):
        return []
    out: list[dict[str, Any]] = []
    for entry in os.scandir(root):
        if not entry.is_dir():
            continue
        tpath = os.path.join(entry.path, ".system_generated", "logs", "transcript.jsonl")
        if not os.path.isfile(tpath):
            continue
        try:
            mtime = os.path.getmtime(tpath)
        except OSError:
            continue
        title, ws, msgs = _parse_agy_transcript(tpath, max_msgs=6)
        if not msgs:
            continue
        preview = msgs[-1]["content_md"][:100].replace("\n", " ")
        out.append(
            {
                "agent": "agy",
                "native_session_id": entry.name,
                "title": title,
                "workspace": ws,
                "updated_at": mtime,
                "preview": preview,
                "message_count": len(msgs),
            }
        )
    return out


def _extract_claude_content(content: Any) -> str:
    if isinstance(content, str):
        return content.strip()
    if isinstance(content, list):
        parts: list[str] = []
        for blk in content:
            if isinstance(blk, dict) and blk.get("type") == "text":
                t = str(blk.get("text") or "").strip()
                if t:
                    parts.append(t)
        return "\n\n".join(parts).strip()
    return ""


def _parse_claude_jsonl(path: str, max_msgs: int = 60) -> tuple[str, str, list[dict[str, str]]]:
    msgs: list[dict[str, str]] = []
    title = ""
    workspace = get_default_workspace()
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                if obj.get("isSidechain") or obj.get("isMeta"):
                    continue
                if isinstance(obj.get("cwd"), str) and os.path.isdir(obj["cwd"]):
                    workspace = obj["cwd"]
                att = obj.get("attachment")
                if isinstance(att, dict):
                    snap = att.get("snapshot")
                    if isinstance(snap, dict) and isinstance(snap.get("workingDirectory"), str):
                        if os.path.isdir(snap["workingDirectory"]):
                            workspace = snap["workingDirectory"]
                typ = obj.get("type")
                if typ in ("user", "assistant"):
                    msg_obj = obj.get("message") or {}
                    txt = _extract_claude_content(msg_obj.get("content"))
                    if not txt or txt.startswith("<local-command") or txt.startswith("<command-name>"):
                        continue
                    if typ == "user" and not title:
                        title = _clean_title(txt)
                    msgs.append({"role": typ, "content_md": txt})
    except OSError:
        pass
    return title or "Claude Session", workspace, msgs[-max_msgs:]


def _scan_claude() -> list[dict[str, Any]]:
    base = _account_home("claude", "~/.claude")
    proj_dir = os.path.join(base, "projects")
    if not os.path.isdir(proj_dir):
        return []
    out: list[dict[str, Any]] = []
    for path in glob.glob(os.path.join(proj_dir, "*", "*.jsonl")):
        sid = os.path.splitext(os.path.basename(path))[0]
        if sid.startswith("agent-"):
            continue
        try:
            mtime = os.path.getmtime(path)
        except OSError:
            continue
        title, ws, msgs = _parse_claude_jsonl(path, max_msgs=6)
        if not msgs:
            continue
        preview = msgs[-1]["content_md"][:100].replace("\n", " ")
        out.append(
            {
                "agent": "claude",
                "native_session_id": sid,
                "title": title,
                "workspace": ws,
                "updated_at": mtime,
                "preview": preview,
                "message_count": len(msgs),
            }
        )
    return out


def _parse_codex_jsonl(path: str, max_msgs: int = 60) -> tuple[str, str, str, list[dict[str, str]]]:
    sid = os.path.splitext(os.path.basename(path))[0]
    title = ""
    workspace = get_default_workspace()
    msgs: list[dict[str, str]] = []
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except Exception:
                    continue
                t = obj.get("type", "")
                payload = obj.get("payload") if isinstance(obj.get("payload"), dict) else {}
                if t == "session_meta":
                    if payload.get("id"):
                        sid = str(payload["id"])
                    if isinstance(payload.get("cwd"), str) and os.path.isdir(payload["cwd"]):
                        workspace = payload["cwd"]
                elif t == "response_item" and payload.get("type") == "message":
                    role = payload.get("role")
                    if role in ("user", "assistant"):
                        parts = []
                        for c in payload.get("content") or []:
                            if isinstance(c, dict) and isinstance(c.get("text"), str):
                                parts.append(c["text"])
                        txt = "\n".join(parts).strip()
                        if txt:
                            if role == "user" and not title:
                                title = _clean_title(txt)
                            msgs.append({"role": role, "content_md": txt})
    except OSError:
        pass
    return sid, title or "Codex Session", workspace, msgs[-max_msgs:]


def _scan_codex() -> list[dict[str, Any]]:
    base = _account_home("codex", "~/.codex")
    sess_dir = os.path.join(base, "sessions")
    if not os.path.isdir(sess_dir):
        return []
    out: list[dict[str, Any]] = []
    for root, _, files in os.walk(sess_dir):
        for fn in files:
            if not fn.endswith(".jsonl"):
                continue
            path = os.path.join(root, fn)
            try:
                mtime = os.path.getmtime(path)
            except OSError:
                continue
            sid, title, ws, msgs = _parse_codex_jsonl(path, max_msgs=6)
            if not msgs:
                continue
            out.append(
                {
                    "agent": "codex",
                    "native_session_id": sid,
                    "title": title,
                    "workspace": ws,
                    "updated_at": mtime,
                    "preview": msgs[-1]["content_md"][:100].replace("\n", " "),
                    "message_count": len(msgs),
                }
            )
    return out


def _scan_opencode() -> list[dict[str, Any]]:
    db_path = os.environ.get("OPENCODE_DB") or os.path.expanduser("~/.local/share/opencode/opencode.db")
    if not os.path.isfile(db_path):
        return []
    out: list[dict[str, Any]] = []
    try:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        conn.row_factory = sqlite3.Row
        cols = [r[1] for r in conn.execute("PRAGMA table_info(session_v2)").fetchall()]
        if "id" in cols:
            rows = conn.execute(
                "SELECT * FROM session_v2 ORDER BY rowid DESC LIMIT 40"
            ).fetchall()
            for r in rows:
                rd = dict(r)
                sid = str(rd.get("id") or "")
                if not sid:
                    continue
                title = _clean_title(str(rd.get("title") or ""), "OpenCode Session")
                ws = str(rd.get("directory") or rd.get("cwd") or get_default_workspace())
                ts = float(rd.get("time_updated") or rd.get("updated_at") or rd.get("time_created") or 0)
                if ts > 1e12:
                    ts /= 1000.0
                out.append(
                    {
                        "agent": "opencode",
                        "native_session_id": sid,
                        "title": title,
                        "workspace": ws if os.path.isdir(ws) else get_default_workspace(),
                        "updated_at": ts,
                        "preview": "",
                        "message_count": 0,
                    }
                )
        conn.close()
    except Exception:
        pass
    return out


def _scan_kimi() -> list[dict[str, Any]]:
    root = os.path.expanduser("~/.kimi/sessions")
    if not os.path.isdir(root):
        return []
    out: list[dict[str, Any]] = []
    for dirpath, _, files in os.walk(root):
        for fn in files:
            if fn not in ("context.jsonl", "session.jsonl") and not fn.endswith(".jsonl"):
                continue
            path = os.path.join(dirpath, fn)
            sid = os.path.basename(dirpath)
            try:
                mtime = os.path.getmtime(path)
            except OSError:
                continue
            title = "Kimi Session"
            preview = ""
            count = 0
            try:
                with open(path, "r", encoding="utf-8", errors="replace") as f:
                    for line in f:
                        try:
                            obj = json.loads(line)
                        except Exception:
                            continue
                        role = obj.get("role")
                        if role in ("user", "assistant"):
                            txt = _extract_claude_content(obj.get("content"))
                            if txt:
                                count += 1
                                if role == "user" and title == "Kimi Session":
                                    title = _clean_title(txt)
                                preview = txt[:100].replace("\n", " ")
            except OSError:
                continue
            if count == 0:
                continue
            out.append(
                {
                    "agent": "kimi",
                    "native_session_id": sid,
                    "title": title,
                    "workspace": get_default_workspace(),
                    "updated_at": mtime,
                    "preview": preview,
                    "message_count": count,
                }
            )
    return out


def list_native_sessions(agent_filter: str = "", query: str = "", limit: int = 60) -> list[dict[str, Any]]:
    scanners = {
        "agy": _scan_agy,
        "claude": _scan_claude,
        "codex": _scan_codex,
        "opencode": _scan_opencode,
        "kimi": _scan_kimi,
    }
    items: list[dict[str, Any]] = []
    for name, fn in scanners.items():
        if agent_filter and agent_filter != "all" and name != agent_filter:
            continue
        try:
            items.extend(fn())
        except Exception:
            pass

    q = (query or "").strip().lower()
    if q:
        items = [
            it
            for it in items
            if q in it["title"].lower()
            or q in it["preview"].lower()
            or q in it["workspace"].lower()
            or q in it["agent"].lower()
            or q in it["native_session_id"].lower()
        ]
    items.sort(key=lambda x: x.get("updated_at", 0), reverse=True)
    return items[:limit]


def load_native_session(agent: str, native_session_id: str) -> dict[str, Any]:
    if agent == "agy":
        path = os.path.expanduser(
            f"~/.gemini/antigravity-cli/brain/{native_session_id}/.system_generated/logs/transcript.jsonl"
        )
        title, ws, msgs = _parse_agy_transcript(path)
        return {"title": title, "workspace": ws, "messages": msgs}

    if agent == "claude":
        base = _account_home("claude", "~/.claude")
        matches = glob.glob(os.path.join(base, "projects", "*", f"{native_session_id}.jsonl"))
        if matches:
            title, ws, msgs = _parse_claude_jsonl(matches[0])
            return {"title": title, "workspace": ws, "messages": msgs}

    if agent == "codex":
        base = _account_home("codex", "~/.codex")
        for root, _, files in os.walk(os.path.join(base, "sessions")):
            for fn in files:
                if not fn.endswith(".jsonl"):
                    continue
                path = os.path.join(root, fn)
                sid, title, ws, msgs = _parse_codex_jsonl(path)
                if sid == native_session_id:
                    return {"title": title, "workspace": ws, "messages": msgs}

    return {"title": f"{agent} session", "workspace": get_default_workspace(), "messages": []}
