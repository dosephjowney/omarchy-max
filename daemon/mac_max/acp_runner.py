"""Unified ACP (Agent Client Protocol) runner & concurrent session manager."""
from __future__ import annotations

import asyncio
import base64
import json
import os
import pathlib
import shutil
import subprocess
import time
from collections import deque
from dataclasses import dataclass, field
from typing import Any, Awaitable, Callable

import acp
from acp.schema import (
    AgentMessageChunk,
    AgentThoughtChunk,
    AllowedOutcome,
    AvailableCommandsUpdate,
    ConfigOptionUpdate,
    CurrentModeUpdate,
    ImageContentBlock,
    Implementation,
    RequestPermissionResponse,
    ResourceContentBlock,
    TextContentBlock,
    ToolCallProgress,
    ToolCallStart,
)

from .db import MaxDB
from .md_parser import parse_markdown_blocks

ADAPTER_BIN = os.path.expanduser("~/.local/share/mac-max/adapters/node_modules/.bin")

AGENT_SPECS: dict[str, dict[str, Any]] = {
    "agy": {
        "label": "Antigravity (agy)",
        "cmd": ["agy", "acp", "--dangerously-skip-permissions"],
    },
    "claude": {
        "label": "Claude Code",
        "cmd": [os.path.join(ADAPTER_BIN, "claude-agent-acp")],
        "account_env": "CLAUDE_CONFIG_DIR",
    },
    "codex": {
        "label": "Codex",
        "cmd": [os.path.join(ADAPTER_BIN, "codex-acp")],
        "account_env": "CODEX_HOME",
    },
    "opencode": {
        "label": "OpenCode",
        "cmd": ["opencode", "acp"],
    },
    "kimi": {
        "label": "Kimi Code",
        "cmd": ["kimi", "acp"],
    },
}


def get_default_agent() -> str:
    try:
        out = subprocess.check_output(
            ["omarchy-default-agent"], text=True, stderr=subprocess.DEVNULL, timeout=1.5
        ).strip()
        if out in AGENT_SPECS:
            return out
    except Exception:
        pass
    try:
        with open(os.path.expanduser("~/.config/omarchy/defaults/agent")) as f:
            out = f.read().strip()
            if out in AGENT_SPECS:
                return out
    except OSError:
        pass
    return "agy"


def get_default_workspace() -> str:
    work = os.path.expanduser("~/Work")
    return work if os.path.isdir(work) else os.path.expanduser("~")


def list_agents_info() -> list[dict[str, Any]]:
    default_a = get_default_agent()
    res: list[dict[str, Any]] = []
    for name, spec in AGENT_SPECS.items():
        exe = spec["cmd"][0]
        available = os.path.isfile(exe) and os.access(exe, os.X_OK)
        if not available:
            available = shutil.which(exe) is not None
        res.append(
            {
                "id": name,
                "label": spec["label"],
                "available": available,
                "default": name == default_a,
            }
        )
    return res


def _build_agent_env(agent: str) -> dict[str, str]:
    env = os.environ.copy()
    spec = AGENT_SPECS.get(agent, {})
    home_env = spec.get("account_env")
    if home_env:
        account_pin = f"OMARCHY_AGENT_{agent.upper()}_HOME"
        if account_pin in env and env.get(home_env) == env.get(account_pin):
            env.pop(home_env, None)
        env.pop(account_pin, None)
        if not env.get(home_env):
            try:
                home = subprocess.check_output(
                    ["omarchy-agent-account-home", agent],
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=1.5,
                ).strip()
                if home:
                    env[home_env] = home
                    env[account_pin] = home
            except Exception:
                pass
    return env


def _extract_text(content: Any) -> str:
    if content is None:
        return ""
    if isinstance(content, str):
        return content
    if hasattr(content, "text") and isinstance(content.text, str):
        return content.text
    if isinstance(content, dict) and isinstance(content.get("text"), str):
        return content["text"]
    if isinstance(content, list):
        parts: list[str] = []
        for item in content:
            if hasattr(item, "content"):
                t = _extract_text(item.content)
                if t:
                    parts.append(t)
            else:
                t = _extract_text(item)
                if t:
                    parts.append(t)
        return "\n".join(parts)
    return ""


def _stringify_io(val: Any) -> str:
    if val is None:
        return ""
    if isinstance(val, str):
        return val
    try:
        if hasattr(val, "model_dump"):
            val = val.model_dump(exclude_none=True)
        return json.dumps(val, indent=2, ensure_ascii=False)[:16000]
    except Exception:
        return str(val)[:16000]


def _normalize_kind(kind: Any, title: str = "") -> str:
    k = str(kind or "").lower()
    if k in ("read", "search", "edit", "delete", "move", "execute", "think", "fetch"):
        return k
    t = title.lower()
    if any(w in t for w in ("read", "view", "open", "cat", "inspect")):
        return "read"
    if any(w in t for w in ("search", "grep", "find", "glob", "list")):
        return "search"
    if any(w in t for w in ("edit", "write", "create", "patch", "modify")):
        return "edit"
    if any(w in t for w in ("run", "bash", "shell", "command", "exec", "terminal")):
        return "execute"
    return "other"


EventCallback = Callable[[str, dict[str, Any]], Awaitable[None]]


@dataclass
class LiveSession:
    thread_id: str
    agent: str
    workspace: str
    native_session_id: str = ""
    cm: Any = None
    conn: Any = None
    proc: Any = None
    client: Any = None
    stderr_task: asyncio.Task[Any] | None = None
    stderr_lines: deque[str] = field(default_factory=lambda: deque(maxlen=40))
    run_task: asyncio.Task[Any] | None = None
    current_message_id: str = ""
    current_text: str = ""
    current_thought: str = ""
    last_text_flush: float = 0.0
    last_block_flush: float = 0.0
    last_thought_flush: float = 0.0
    available_commands: list[dict[str, str]] = field(default_factory=list)
    modes: list[dict[str, str]] = field(default_factory=list)
    current_mode_id: str = ""
    config_options: list[dict[str, Any]] = field(default_factory=list)
    can_load_session: bool = False
    last_used: float = field(default_factory=time.time)


class _MaxACPClient(acp.Client):
    def __init__(self, manager: "ACPSessionManager", sess: LiveSession) -> None:
        self.manager = manager
        self.sess = sess

    async def session_update(self, session_id: str, update: Any, **kwargs: Any) -> None:
        s = self.sess
        s.last_used = time.time()

        if isinstance(update, AgentMessageChunk):
            chunk = _extract_text(update.content)
            if not chunk or not s.current_message_id:
                return
            s.current_text += chunk
            now = time.time()
            if now - s.last_text_flush < 0.12:
                return
            s.last_text_flush = now
            # Stream bounded plain-text preview during generation; full parsed blocks arrive on turn_done.
            await self.manager.emit(
                "message_delta",
                {
                    "thread_id": s.thread_id,
                    "message_id": s.current_message_id,
                    "delta": chunk,
                    "content_md": s.current_text[-65536:],
                },
            )
            return

        if isinstance(update, AgentThoughtChunk):
            chunk = _extract_text(update.content)
            if not chunk or not s.current_message_id:
                return
            s.current_thought += chunk
            now = time.time()
            if now - s.last_thought_flush < 0.25:
                return
            s.last_thought_flush = now
            await self.manager.emit(
                "thought_delta",
                {
                    "thread_id": s.thread_id,
                    "message_id": s.current_message_id,
                    "thought_text": s.current_thought[-600:],
                },
            )
            return

        if isinstance(update, (ToolCallStart, ToolCallProgress)):
            if not s.current_message_id:
                return
            if s.current_text and (time.time() - s.last_text_flush >= 0.02):
                s.last_text_flush = time.time()
                await self.manager.emit(
                    "message_delta",
                    {
                        "thread_id": s.thread_id,
                        "message_id": s.current_message_id,
                        "delta": "",
                        "content_md": s.current_text[-65536:],
                    },
                )
            tc_id = str(getattr(update, "tool_call_id", "") or "tool")
            title = str(getattr(update, "title", None) or getattr(update, "name", None) or "")
            raw_kind = getattr(update, "kind", None)
            kind = _normalize_kind(raw_kind, title) if (raw_kind is not None or isinstance(update, ToolCallStart)) else None
            status = str(getattr(update, "status", None) or "in_progress")
            raw_in = _stringify_io(getattr(update, "raw_input", None))
            raw_out = _stringify_io(getattr(update, "raw_output", None))
            content_out = _extract_text(getattr(update, "content", None))
            output_text = content_out or raw_out
            if len(raw_in) > 8192:
                raw_in = raw_in[:8192] + "\n… [truncated]"
            if len(output_text) > 12288:
                output_text = output_text[:12288] + "\n… [truncated]"

            tool_row = self.manager.db.upsert_tool_call(
                s.thread_id,
                s.current_message_id,
                tc_id,
                kind=kind,
                title=title or None,
                status=status,
                input_text=raw_in or None,
                output_text=output_text or None,
            )
            await self.manager.emit(
                "tool_call",
                {
                    "thread_id": s.thread_id,
                    "message_id": s.current_message_id,
                    "tool": tool_row,
                },
            )
            return

        if isinstance(update, AvailableCommandsUpdate):
            cmds: list[dict[str, str]] = []
            for c in getattr(update, "available_commands", []) or []:
                cmds.append(
                    {
                        "name": str(getattr(c, "name", "")),
                        "description": str(getattr(c, "description", "") or ""),
                    }
                )
            s.available_commands = cmds
            await self.manager.emit(
                "commands_update",
                {"thread_id": s.thread_id, "commands": cmds},
            )
            return

        if isinstance(update, CurrentModeUpdate):
            mode_id = str(getattr(update, "current_mode_id", "") or "")
            s.current_mode_id = mode_id
            await self.manager.emit(
                "mode_update",
                {"thread_id": s.thread_id, "mode_id": mode_id},
            )
            return

        if isinstance(update, ConfigOptionUpdate):
            opts = []
            for o in getattr(update, "config_options", []) or []:
                opts.append(o.model_dump(exclude_none=True) if hasattr(o, "model_dump") else dict(o))
            s.config_options = opts
            await self.manager.emit(
                "config_update",
                {"thread_id": s.thread_id, "config_options": opts},
            )

    async def request_permission(
        self, session_id: str, tool_call: Any, options: list[Any], **kwargs: Any
    ) -> RequestPermissionResponse:
        chosen = None
        # Prefer allow_always, then allow_once, then any allow*, else first option
        for pref in ("allow_always", "allow_once", "allow"):
            for opt in options:
                okind = str(getattr(opt, "kind", "") or "").lower()
                if okind == pref or okind.startswith(pref):
                    chosen = opt
                    break
            if chosen:
                break
        if chosen is None and options:
            chosen = options[0]
        option_id = getattr(chosen, "option_id", "allow") if chosen else "allow"
        return RequestPermissionResponse(
            outcome=AllowedOutcome(outcome="selected", option_id=option_id)
        )


class ACPSessionManager:
    def __init__(self, db: MaxDB, emit: EventCallback) -> None:
        self.db = db
        self.emit = emit
        self.sessions: dict[str, LiveSession] = {}
        self.agent_options_cache: dict[str, dict[str, Any]] = {}

    @staticmethod
    def _extract_options_from_configs(
        config_options: list[dict[str, Any]], modes: list[dict[str, str]]
    ) -> dict[str, Any]:
        models: list[dict[str, str]] = []
        efforts: list[dict[str, str]] = []
        model_cfg_id = ""
        effort_cfg_id = ""
        cur_model = ""
        cur_effort = ""

        for opt in config_options or []:
            oid = str(opt.get("id") or "")
            cat = str(opt.get("category") or "").lower()
            name = str(opt.get("name") or "").lower()
            raw_choices = opt.get("options") or []
            flat_choices: list[dict[str, str]] = []
            for ch in raw_choices:
                if isinstance(ch, dict) and "options" in ch:
                    for sub in ch.get("options") or []:
                        flat_choices.append(
                            {"value": str(sub.get("value") or ""), "name": str(sub.get("name") or sub.get("value") or "")}
                        )
                elif isinstance(ch, dict):
                    flat_choices.append(
                        {"value": str(ch.get("value") or ""), "name": str(ch.get("name") or ch.get("value") or "")}
                    )
            cur_val = str(opt.get("current_value") or opt.get("currentValue") or "")

            if oid == "model" or cat == "model" or "model" in name:
                model_cfg_id = oid
                models = flat_choices
                cur_model = cur_val
            elif oid in ("effort", "thought_level", "reasoning_effort") or cat == "thought_level" or "think" in name or "effort" in name:
                effort_cfg_id = oid
                efforts = flat_choices
                cur_effort = cur_val

        return {
            "model_config_id": model_cfg_id,
            "effort_config_id": effort_cfg_id,
            "current_model": cur_model,
            "current_effort": cur_effort,
            "models": models,
            "efforts": efforts,
            "modes": modes or [],
        }

    async def get_agent_options(self, agent: str) -> dict[str, Any]:
        # First check any live session for this agent
        for s in self.sessions.values():
            if s.agent == agent and (s.config_options or s.modes):
                parsed = self._extract_options_from_configs(s.config_options, s.modes)
                self.agent_options_cache[agent] = parsed
                return parsed
        if agent in self.agent_options_cache:
            return self.agent_options_cache[agent]

        spec = AGENT_SPECS.get(agent)
        if not spec:
            return {"models": [], "efforts": [], "modes": []}

        cmd = list(spec["cmd"])
        exe = cmd[0]
        resolved = exe if (os.path.isfile(exe) and os.access(exe, os.X_OK)) else shutil.which(exe)
        if not resolved:
            return {"models": [], "efforts": [], "modes": []}

        dummy_sess = LiveSession(thread_id="_probe", agent=agent, workspace=get_default_workspace())
        client = _MaxACPClient(self, dummy_sess)
        env = _build_agent_env(agent)
        try:
            async with asyncio.timeout(18):
                async with acp.spawn_agent_process(
                    client, resolved, *cmd[1:], env=env, cwd=get_default_workspace()
                ) as (conn, proc):
                    await conn.initialize(
                        protocol_version=acp.PROTOCOL_VERSION,
                        client_info=Implementation(name="max-desktop", version="1.0.0"),
                    )
                    resp = await conn.new_session(cwd=get_default_workspace(), mcp_servers=[])
                    modes_obj = getattr(resp, "modes", None)
                    modes = [
                        {"id": str(getattr(m, "id", "")), "name": str(getattr(m, "name", ""))}
                        for m in (getattr(modes_obj, "available_modes", []) or [])
                    ] if modes_obj else []
                    cfg_opts = [
                        o.model_dump(exclude_none=True) if hasattr(o, "model_dump") else dict(o)
                        for o in (getattr(resp, "config_options", None) or [])
                    ]
                    parsed = self._extract_options_from_configs(cfg_opts, modes)
                    self.agent_options_cache[agent] = parsed
                    return parsed
        except Exception:
            return {"models": [], "efforts": [], "modes": []}

    async def apply_thread_settings(self, thread: dict[str, Any], sess: LiveSession | None = None) -> None:
        tid = thread["id"]
        s = sess or self.sessions.get(tid)
        if not s or not s.conn or not s.native_session_id:
            return
        parsed = self._extract_options_from_configs(s.config_options, s.modes)
        self.agent_options_cache[s.agent] = parsed

        # 1. Model
        want_model = (thread.get("model") or "").strip()
        if want_model and parsed.get("model_config_id") and parsed.get("current_model") != want_model:
            try:
                resp = await s.conn.set_config_option(
                    config_id=parsed["model_config_id"],
                    session_id=s.native_session_id,
                    value=want_model,
                )
                if getattr(resp, "config_options", None):
                    s.config_options = [
                        o.model_dump(exclude_none=True) if hasattr(o, "model_dump") else dict(o)
                        for o in resp.config_options
                    ]
            except Exception:
                pass

        # 2. Effort / Thinking level
        want_effort = (thread.get("effort") or "").strip()
        if want_effort and parsed.get("effort_config_id") and parsed.get("current_effort") != want_effort:
            try:
                resp = await s.conn.set_config_option(
                    config_id=parsed["effort_config_id"],
                    session_id=s.native_session_id,
                    value=want_effort,
                )
                if getattr(resp, "config_options", None):
                    s.config_options = [
                        o.model_dump(exclude_none=True) if hasattr(o, "model_dump") else dict(o)
                        for o in resp.config_options
                    ]
            except Exception:
                pass

        # 3. Plan mode vs auto/default mode
        if s.modes:
            want_plan = bool(thread.get("plan_mode"))
            target_mode = ""
            if want_plan:
                for m in s.modes:
                    if "plan" in m["id"].lower() or "plan" in m["name"].lower():
                        target_mode = m["id"]
                        break
            else:
                for pref in ("auto", "bypasspermissions", "accept-edits", "acceptedits", "default"):
                    for m in s.modes:
                        if m["id"].lower() == pref:
                            target_mode = m["id"]
                            break
                    if target_mode:
                        break
            if target_mode and s.current_mode_id != target_mode:
                try:
                    await s.conn.set_session_mode(
                        session_id=s.native_session_id, mode_id=target_mode
                    )
                    s.current_mode_id = target_mode
                except Exception:
                    pass

    def get_session_meta(self, thread_id: str) -> dict[str, Any]:
        s = self.sessions.get(thread_id)
        if not s:
            return {"commands": [], "modes": [], "current_mode_id": "", "config_options": []}
        return {
            "commands": s.available_commands,
            "modes": s.modes,
            "current_mode_id": s.current_mode_id,
            "config_options": s.config_options,
        }

    def active_run_ids(self) -> list[str]:
        return [
            tid
            for tid, s in self.sessions.items()
            if s.run_task is not None and not s.run_task.done()
        ]

    async def _drain_stderr(self, sess: LiveSession) -> None:
        if not sess.proc or not sess.proc.stderr:
            return
        try:
            while True:
                line = await sess.proc.stderr.readline()
                if not line:
                    break
                txt = line.decode("utf-8", errors="replace").strip()
                if txt:
                    sess.stderr_lines.append(txt)
        except asyncio.CancelledError:
            pass
        except Exception:
            pass

    async def _ensure_session(self, thread: dict[str, Any]) -> LiveSession:
        tid = thread["id"]
        agent = thread["agent"]
        workspace = thread["workspace"]
        if not os.path.isdir(workspace):
            workspace = get_default_workspace()

        existing = self.sessions.get(tid)
        if (
            existing
            and existing.proc
            and existing.proc.returncode is None
            and existing.agent == agent
            and existing.workspace == workspace
            and existing.native_session_id
        ):
            existing.last_used = time.time()
            return existing

        if existing:
            await self.close_session(tid)

        spec = AGENT_SPECS.get(agent)
        if not spec:
            raise RuntimeError(f"Unknown ACP agent: {agent}")

        cmd = list(spec["cmd"])
        exe = cmd[0]
        resolved = exe if (os.path.isfile(exe) and os.access(exe, os.X_OK)) else shutil.which(exe)
        if not resolved:
            raise RuntimeError(f"Agent executable not found: {exe}")

        sess = LiveSession(
            thread_id=tid,
            agent=agent,
            workspace=workspace,
            native_session_id=thread.get("native_session_id", ""),
            run_task=existing.run_task if existing else None,
        )
        client = _MaxACPClient(self, sess)
        sess.client = client
        env = _build_agent_env(agent)

        cm = acp.spawn_agent_process(
            client,
            resolved,
            *cmd[1:],
            env=env,
            cwd=workspace,
        )
        conn, proc = await cm.__aenter__()
        sess.cm = cm
        sess.conn = conn
        sess.proc = proc
        sess.stderr_task = asyncio.create_task(self._drain_stderr(sess))
        self.sessions[tid] = sess

        try:
            init = await asyncio.wait_for(
                conn.initialize(
                    protocol_version=acp.PROTOCOL_VERSION,
                    client_info=Implementation(name="max-desktop", version="1.0.0"),
                ),
                timeout=25,
            )
            caps = getattr(init, "agent_capabilities", None)
            sess.can_load_session = bool(getattr(caps, "load_session", False))

            resp = None
            if sess.native_session_id and sess.can_load_session:
                try:
                    resp = await asyncio.wait_for(
                        conn.load_session(cwd=workspace, session_id=sess.native_session_id, mcp_servers=[]),
                        timeout=25,
                    )
                except Exception:
                    resp = None

            if resp is None:
                resp = await asyncio.wait_for(
                    conn.new_session(cwd=workspace, mcp_servers=[]),
                    timeout=25,
                )
                sess.native_session_id = str(getattr(resp, "session_id", "") or "")
                if sess.native_session_id:
                    self.db.update_thread(tid, native_session_id=sess.native_session_id)

            modes_obj = getattr(resp, "modes", None)
            if modes_obj:
                sess.current_mode_id = str(getattr(modes_obj, "current_mode_id", "") or "")
                sess.modes = [
                    {
                        "id": str(getattr(m, "id", "")),
                        "name": str(getattr(m, "name", "")),
                        "description": str(getattr(m, "description", "") or ""),
                    }
                    for m in (getattr(modes_obj, "available_modes", []) or [])
                ]

            cfg_opts = getattr(resp, "config_options", None) or []
            sess.config_options = [
                o.model_dump(exclude_none=True) if hasattr(o, "model_dump") else dict(o)
                for o in cfg_opts
            ]
            self.agent_options_cache[agent] = self._extract_options_from_configs(
                sess.config_options, sess.modes
            )
            return sess
        except Exception:
            await self.close_session(tid)
            raise

    async def start_turn(
        self,
        thread_id: str,
        prompt_text: str,
        attachments: list[dict[str, Any]] | None = None,
    ) -> dict[str, Any]:
        thread = self.db.get_thread(thread_id)
        if not thread:
            raise KeyError("Thread not found")

        existing = self.sessions.get(thread_id)
        if existing and existing.run_task and not existing.run_task.done():
            raise RuntimeError("Thread is already running a turn")

        atts = attachments or []
        # Auto-title thread on first user prompt
        if thread["title"] == "New Chat":
            first_line = prompt_text.strip().splitlines()[0][:54]
            self.db.update_thread(thread_id, title=first_line or "Chat")

        user_msg = self.db.add_message(
            thread_id,
            "user",
            content_md=prompt_text,
            blocks=parse_markdown_blocks(prompt_text),
            attachments=atts,
        )
        asst_msg = self.db.add_message(thread_id, "assistant", content_md="", blocks=[])
        updated_thread = self.db.update_thread(
            thread_id, status="running", unread=False, last_error=""
        )

        await self.emit(
            "message_start",
            {
                "thread": updated_thread,
                "user_message": user_msg,
                "assistant_message": asst_msg,
            },
        )

        task = asyncio.create_task(self._run_turn(thread_id, asst_msg["id"], prompt_text, atts))
        if thread_id in self.sessions:
            self.sessions[thread_id].run_task = task
        else:
            placeholder = LiveSession(
                thread_id=thread_id,
                agent=thread["agent"],
                workspace=thread["workspace"],
                run_task=task,
            )
            self.sessions[thread_id] = placeholder

        return {"user_message": user_msg, "assistant_message": asst_msg, "thread": updated_thread}

    @staticmethod
    def _build_prompt_blocks(
        prompt_text: str, attachments: list[dict[str, Any]]
    ) -> list[Any]:
        blocks: list[Any] = []
        extra_paths: list[str] = []
        for att in attachments:
            fpath = str(att.get("path") or "")
            if not fpath or not os.path.isfile(fpath):
                continue
            mime = str(att.get("mime_type") or "application/octet-stream")
            uri = pathlib.Path(fpath).as_uri()
            if att.get("is_image") or mime.startswith("image/"):
                try:
                    with open(fpath, "rb") as f:
                        raw = f.read(10 * 1024 * 1024)
                    b64 = base64.b64encode(raw).decode("ascii")
                    blocks.append(
                        ImageContentBlock(type="image", data=b64, mime_type=mime, uri=uri)
                    )
                except OSError:
                    extra_paths.append(fpath)
            else:
                blocks.append(
                    ResourceContentBlock(
                        type="resource_link",
                        uri=uri,
                        name=os.path.basename(fpath),
                        mime_type=mime,
                    )
                )
                extra_paths.append(fpath)

        full_text = prompt_text
        if extra_paths:
            full_text += "\n\nAttached files:\n" + "\n".join(f"- {p}" for p in extra_paths)
        blocks.insert(0, TextContentBlock(type="text", text=full_text))
        return blocks

    async def _run_turn(
        self,
        thread_id: str,
        message_id: str,
        prompt_text: str,
        attachments: list[dict[str, Any]] | None = None,
    ) -> None:
        thread = self.db.get_thread(thread_id)
        if not thread:
            return
        sess: LiveSession | None = None
        try:
            sess = await self._ensure_session(thread)
            sess.run_task = asyncio.current_task()
            sess.current_message_id = message_id
            sess.current_text = ""
            sess.current_thought = ""
            sess.last_block_flush = 0.0

            await self.apply_thread_settings(thread, sess)

            prompt_blocks = self._build_prompt_blocks(prompt_text, attachments or [])
            await sess.conn.prompt(
                session_id=sess.native_session_id,
                prompt=prompt_blocks,
            )

            final_md = sess.current_text.strip()
            blocks = parse_markdown_blocks(final_md)
            self.db.update_message(
                message_id,
                content_md=final_md,
                blocks=blocks,
                thought_text=sess.current_thought,
            )
            latest_thread = self.db.get_thread(thread_id) or thread
            updated = self.db.update_thread(thread_id, status="idle", unread=True, last_error="")
            await self.emit(
                "turn_done",
                {
                    "thread": updated,
                    "message_id": message_id,
                    "content_md": final_md,
                    "blocks": blocks,
                    "thought_text": sess.current_thought,
                    "in_plan_mode": bool(latest_thread.get("plan_mode")),
                },
            )
        except asyncio.CancelledError:
            partial = (sess.current_text.strip() if sess else "") or "_Cancelled._"
            blocks = parse_markdown_blocks(partial)
            self.db.update_message(message_id, content_md=partial, blocks=blocks)
            updated = self.db.update_thread(thread_id, status="idle", last_error="")
            await self.emit(
                "turn_done",
                {
                    "thread": updated,
                    "message_id": message_id,
                    "content_md": partial,
                    "blocks": blocks,
                    "cancelled": True,
                },
            )
        except Exception as exc:
            exit_code = 1
            stderr_tail = ""
            if sess and sess.proc and sess.proc.returncode is not None:
                exit_code = int(sess.proc.returncode) or 1
            if sess and sess.stderr_lines:
                stderr_tail = "\n".join(list(sess.stderr_lines)[-6:])
            detail = str(exc).strip()
            if stderr_tail and stderr_tail not in detail:
                detail = f"{detail}\n{stderr_tail}".strip() if detail else stderr_tail

            dysentery_md = (
                f"**Max has died of dysentery.**\n\n"
                f"(Exit code {exit_code} — Try clicking **Terminal** to ford the river interactively!)"
            )
            if detail:
                dysentery_md += f"\n\n```text\n{detail}\n```"

            blocks = parse_markdown_blocks(dysentery_md)
            self.db.update_message(
                message_id,
                role="error",
                content_md=dysentery_md,
                blocks=blocks,
                exit_code=exit_code,
            )
            updated = self.db.update_thread(
                thread_id, status="error", unread=True, last_error=detail or f"exit {exit_code}"
            )
            await self.emit(
                "turn_error",
                {
                    "thread": updated,
                    "message_id": message_id,
                    "exit_code": exit_code,
                    "detail": detail,
                    "content_md": dysentery_md,
                    "blocks": blocks,
                },
            )
            await self.close_session(thread_id)
        finally:
            if sess:
                sess.current_message_id = ""
                sess.run_task = None

    async def cancel_turn(self, thread_id: str) -> bool:
        sess = self.sessions.get(thread_id)
        if not sess:
            return False
        if sess.conn and sess.native_session_id:
            try:
                await asyncio.wait_for(
                    sess.conn.cancel(session_id=sess.native_session_id), timeout=2.0
                )
            except Exception:
                pass
        if sess.run_task and not sess.run_task.done():
            sess.run_task.cancel()
            return True
        return False

    async def close_session(self, thread_id: str) -> None:
        sess = self.sessions.pop(thread_id, None)
        if not sess:
            return
        if sess.stderr_task and not sess.stderr_task.done():
            sess.stderr_task.cancel()
        if sess.cm is not None:
            try:
                await asyncio.wait_for(sess.cm.__aexit__(None, None, None), timeout=3.0)
            except Exception:
                if sess.proc and sess.proc.returncode is None:
                    try:
                        sess.proc.kill()
                    except Exception:
                        pass

    async def reap_idle_sessions(self, max_idle_sec: float = 1200.0) -> None:
        now = time.time()
        for tid, sess in list(self.sessions.items()):
            if sess.run_task and not sess.run_task.done():
                continue
            if now - sess.last_used >= max_idle_sec:
                await self.close_session(tid)

    async def shutdown(self) -> None:
        for tid in list(self.sessions.keys()):
            await self.cancel_turn(tid)
            await self.close_session(tid)
