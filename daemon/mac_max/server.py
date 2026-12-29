"""Local HTTP + SSE daemon for Max multi-agent desktop UI."""
from __future__ import annotations

import asyncio
import hmac
import json
import os
import secrets
import signal
import subprocess
from typing import Any

from aiohttp import web

from .acp_runner import ACPSessionManager, get_default_agent, get_default_workspace, list_agents_info
from .db import DB_DIR, MaxDB
from .extras import (
    browse_folder_dialog,
    discover_local_commands,
    get_active_window_cwd,
    list_quick_workspaces,
    paste_clipboard_image,
    register_attachment,
    voice_start,
    voice_status,
    voice_stop_and_read,
)
from .md_parser import parse_markdown_blocks
from .native_sessions import list_native_sessions, load_native_session

def _runtime_dir() -> str:
    base = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    return os.path.join(base, "mac-max")


RUNTIME_DIR = _runtime_dir()
DEFAULT_SOCKET = os.environ.get("MAC_MAX_SOCKET") or os.path.join(RUNTIME_DIR, "daemon.sock")
TOKEN_PATH = os.path.join(RUNTIME_DIR, "auth.token")
CURL_CFG_PATH = os.path.join(RUNTIME_DIR, "curl.cfg")
DAEMON_INFO = os.path.join(DB_DIR, "daemon.json")
MAX_EVENT_BYTES = 196608  # 192 KiB hard cap per streamed event line
DEFAULT_HISTORY_PAGE_SIZE = 30
MAX_HISTORY_PAGE_BYTES = 384 * 1024  # 384 KiB per paged history response


def _encode_bounded_event(
    event: str, payload: dict[str, Any], max_bytes: int = MAX_EVENT_BYTES
) -> bytes:
    """Serialize an NDJSON event line strictly within max_bytes."""
    raw = (json.dumps({"event": event, "data": payload}, ensure_ascii=False) + "\n").encode("utf-8")
    if len(raw) <= max_bytes:
        return raw

    trimmed = dict(payload)
    trimmed["truncated"] = True
    trimmed.pop("blocks", None)
    if isinstance(trimmed.get("thought_text"), str) and len(trimmed["thought_text"]) > 2048:
        trimmed["thought_text"] = trimmed["thought_text"][-2048:]
    if isinstance(trimmed.get("tool"), dict):
        tool_copy = dict(trimmed["tool"])
        if isinstance(tool_copy.get("input_text"), str) and len(tool_copy["input_text"]) > 2048:
            tool_copy["input_text"] = tool_copy["input_text"][:2048] + "\n… [truncated]"
        if isinstance(tool_copy.get("output_text"), str) and len(tool_copy["output_text"]) > 4096:
            tool_copy["output_text"] = tool_copy["output_text"][:4096] + "\n… [truncated]"
        trimmed["tool"] = tool_copy

    raw = (json.dumps({"event": event, "data": trimmed}, ensure_ascii=False) + "\n").encode("utf-8")
    if len(raw) <= max_bytes:
        return raw

    if isinstance(trimmed.get("content_md"), str):
        budget = max(1024, (max_bytes - 4096) // 2)
        trimmed["content_md"] = trimmed["content_md"][:budget] + "\n\n… [response truncated in stream; refreshing]"
    raw = (json.dumps({"event": event, "data": trimmed}, ensure_ascii=False) + "\n").encode("utf-8")
    if len(raw) <= max_bytes:
        return raw

    minimal = {
        "event": event,
        "data": {
            "thread_id": trimmed.get("thread_id") or (trimmed.get("thread") or {}).get("id", ""),
            "message_id": trimmed.get("message_id", ""),
            "truncated": True,
        },
    }
    return (json.dumps(minimal, ensure_ascii=False) + "\n").encode("utf-8")


def _write_restricted(path: str, content: str) -> None:
    tmp = f"{path}.tmp.{os.getpid()}"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        os.write(fd, content.encode("utf-8"))
    finally:
        os.close(fd)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


class MaxDaemonServer:
    def __init__(self, socket_path: str = DEFAULT_SOCKET) -> None:
        self.socket_path = socket_path
        self.auth_token = secrets.token_hex(32)
        self.db = MaxDB()
        self.sse_queues: set[asyncio.Queue[tuple[str, dict[str, Any]] | None]] = set()
        self.ui_state: dict[str, bool] = {"balloon_open": False, "window_open": False}
        self.manager = ACPSessionManager(self.db, self.broadcast)
        self.app = web.Application(middlewares=[self._auth_middleware])
        self._register_routes()

    @web.middleware
    async def _auth_middleware(self, request: web.Request, handler: Any) -> web.StreamResponse:
        expected = f"Bearer {self.auth_token}"
        provided = request.headers.get("Authorization", "")
        if not hmac.compare_digest(provided, expected):
            return web.json_response({"error": "unauthorized"}, status=401)
        return await handler(request)

    def _is_max_visible_on_active_workspace(self) -> bool:
        if self.ui_state.get("balloon_open"):
            return True
        if not self.ui_state.get("window_open"):
            return False
        try:
            aw = json.loads(
                subprocess.check_output(
                    ["hyprctl", "activeworkspace", "-j"],
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=1.0,
                )
            )
            ws_id = aw.get("id")
            clients = json.loads(
                subprocess.check_output(
                    ["hyprctl", "clients", "-j"],
                    text=True,
                    stderr=subprocess.DEVNULL,
                    timeout=1.0,
                )
            )
            for c in clients:
                title = str(c.get("title") or "")
                if title.startswith("Max —") and c.get("mapped") and not c.get("hidden"):
                    if (c.get("workspace") or {}).get("id") == ws_id:
                        return True
        except Exception:
            pass
        return False

    def _maybe_notify_completion(self, event: str, data: dict[str, Any]) -> None:
        if event not in ("turn_done", "turn_error") or data.get("cancelled"):
            return
        if self._is_max_visible_on_active_workspace():
            return
        thread = data.get("thread") or {}
        title = thread.get("title") or "Max"
        agent = thread.get("agent") or ""
        if event == "turn_error":
            summary = f"Max died of dysentery ({agent})"
            body = f"{title}: exit {data.get('exit_code', 1)}"
        else:
            summary = f"Max finished ({agent})"
            raw = (data.get("content_md") or "").strip().replace("\n", " ")
            body = f"{title} — {raw[:110]}" if raw else title
        try:
            subprocess.Popen(
                ["omarchy-notification-send", summary, body],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except Exception:
            pass

    async def broadcast(self, event: str, data: dict[str, Any]) -> None:
        self._maybe_notify_completion(event, data)
        dead: list[asyncio.Queue[tuple[str, dict[str, Any]] | None]] = []
        for q in self.sse_queues:
            try:
                q.put_nowait((event, data))
            except asyncio.QueueFull:
                dead.append(q)
        for q in dead:
            self.sse_queues.discard(q)

    def _register_routes(self) -> None:
        r = self.app.router
        r.add_get("/health", self.handle_health)
        r.add_get("/events", self.handle_events)
        r.add_get("/stream", self.handle_ndjson_stream)
        r.add_get("/threads", self.handle_list_threads)
        r.add_post("/threads", self.handle_create_thread)
        r.add_get("/threads/{id}", self.handle_get_thread)
        r.add_patch("/threads/{id}", self.handle_update_thread)
        r.add_delete("/threads/{id}", self.handle_delete_thread)
        r.add_post("/threads/{id}/messages", self.handle_send_message)
        r.add_post("/threads/{id}/approve-plan", self.handle_approve_plan)
        r.add_post("/threads/{id}/cancel", self.handle_cancel)
        r.add_post("/threads/{id}/terminal", self.handle_open_terminal)
        r.add_get("/agents/{agent}/options", self.handle_agent_options)
        r.add_get("/commands", self.handle_commands)
        r.add_get("/workspaces", self.handle_workspaces)
        r.add_post("/workspaces/browse", self.handle_browse_workspace)
        r.add_post("/attachments/paste", self.handle_paste_attachment)
        r.add_post("/attachments/register", self.handle_register_attachment)
        r.add_get("/voice/status", self.handle_voice_status)
        r.add_post("/voice/start", self.handle_voice_start)
        r.add_post("/voice/stop", self.handle_voice_stop)
        r.add_get("/native-sessions", self.handle_list_native_sessions)
        r.add_post("/native-sessions/import", self.handle_import_native_session)
        r.add_post("/ui/open", self.handle_ui_open)
        r.add_post("/ui/state", self.handle_ui_state)
        r.add_post("/clipboard/copy", self.handle_clipboard_copy)

    async def handle_health(self, request: web.Request) -> web.Response:
        return web.json_response(
            {
                "ok": True,
                "socket": self.socket_path,
                "default_agent": get_default_agent(),
                "default_workspace": get_default_workspace(),
                "agents": list_agents_info(),
                "active_runs": self.manager.active_run_ids(),
            }
        )

    async def handle_events(self, request: web.Request) -> web.StreamResponse:
        resp = web.StreamResponse(
            status=200,
            headers={
                "Content-Type": "text/event-stream",
                "Cache-Control": "no-cache",
                "Connection": "keep-alive",
                "X-Accel-Buffering": "no",
            },
        )
        await resp.prepare(request)
        q: asyncio.Queue[tuple[str, dict[str, Any]] | None] = asyncio.Queue(maxsize=256)
        self.sse_queues.add(q)
        try:
            hello = json.dumps(
                {
                    "default_agent": get_default_agent(),
                    "active_runs": self.manager.active_run_ids(),
                }
            )
            await resp.write(f"event: ready\ndata: {hello}\n\n".encode("utf-8"))
            while True:
                try:
                    item = await asyncio.wait_for(q.get(), timeout=20.0)
                    if item is None:
                        break
                    ev, payload = item
                    bounded = json.loads(_encode_bounded_event(ev, payload).decode("utf-8"))
                    encoded = json.dumps(bounded["data"], ensure_ascii=False)
                    await resp.write(f"event: {ev}\ndata: {encoded}\n\n".encode("utf-8"))
                except asyncio.TimeoutError:
                    await resp.write(b": keepalive\n\n")
        except (asyncio.CancelledError, ConnectionResetError, BrokenPipeError):
            pass
        finally:
            self.sse_queues.discard(q)
        return resp

    async def handle_ndjson_stream(self, request: web.Request) -> web.StreamResponse:
        resp = web.StreamResponse(
            status=200,
            headers={
                "Content-Type": "application/x-ndjson",
                "Cache-Control": "no-cache",
                "Connection": "keep-alive",
                "X-Accel-Buffering": "no",
            },
        )
        await resp.prepare(request)
        q: asyncio.Queue[tuple[str, dict[str, Any]] | None] = asyncio.Queue(maxsize=256)
        self.sse_queues.add(q)
        try:
            hello = json.dumps(
                {
                    "event": "ready",
                    "data": {
                        "default_agent": get_default_agent(),
                        "active_runs": self.manager.active_run_ids(),
                    },
                },
                ensure_ascii=False,
            )
            await resp.write((hello + "\n").encode("utf-8"))
            while True:
                try:
                    item = await asyncio.wait_for(q.get(), timeout=20.0)
                    if item is None:
                        break
                    ev, payload = item
                    await resp.write(_encode_bounded_event(ev, payload))
                except asyncio.TimeoutError:
                    await resp.write(b'{"event":"ping","data":{}}\n')
        except (asyncio.CancelledError, ConnectionResetError, BrokenPipeError):
            pass
        finally:
            self.sse_queues.discard(q)
        return resp

    async def handle_list_threads(self, request: web.Request) -> web.Response:
        q = request.query.get("q", "")
        inc = request.query.get("include_archived", "0") in ("1", "true", "yes")
        try:
            limit = int(request.query.get("limit", "100"))
        except ValueError:
            limit = 100
        threads = self.db.list_threads(query=q, include_archived=inc, limit=limit)
        return web.json_response({"threads": threads, "default_agent": get_default_agent()})

    async def handle_create_thread(self, request: web.Request) -> web.Response:
        body = await request.json() if request.can_read_body else {}
        agent = body.get("agent") or get_default_agent()
        workspace = body.get("workspace") or get_default_workspace()
        title = body.get("title") or "New Chat"
        plan_mode = bool(body.get("plan_mode", False))
        thread = self.db.create_thread(
            agent=agent,
            workspace=workspace,
            title=title,
            plan_mode=plan_mode,
        )
        await self.broadcast("thread_updated", {"thread": thread})
        return web.json_response({"thread": thread}, status=201)

    async def handle_get_thread(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        try:
            limit = int(request.query.get("limit", str(DEFAULT_HISTORY_PAGE_SIZE)))
        except ValueError:
            limit = DEFAULT_HISTORY_PAGE_SIZE
        before_id = request.query.get("before_id", "").strip()
        before_created_at: float | None = None
        raw_before_ts = request.query.get("before_created_at", "").strip()
        if raw_before_ts:
            try:
                before_created_at = float(raw_before_ts)
            except ValueError:
                before_created_at = None

        detail = self.db.get_thread_detail(
            tid,
            limit=limit,
            before_created_at=before_created_at,
            before_id=before_id,
            max_bytes=MAX_HISTORY_PAGE_BYTES,
        )
        if not detail:
            return web.json_response({"error": "not found"}, status=404)
        detail["session_meta"] = self.manager.get_session_meta(tid)
        return web.json_response(detail)

    async def handle_update_thread(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        body = await request.json()
        old = self.db.get_thread(tid)
        if not old:
            return web.json_response({"error": "not found"}, status=404)
        updated = self.db.update_thread(tid, **body)
        if updated and (old["agent"] != updated["agent"] or old["workspace"] != updated["workspace"]):
            # Switching agent/workspace resets native ACP binding cleanly
            await self.manager.close_session(tid)
            updated = self.db.update_thread(tid, native_session_id="")
        elif updated and any(k in body for k in ("model", "effort", "plan_mode")):
            await self.manager.apply_thread_settings(updated)
        await self.broadcast("thread_updated", {"thread": updated})
        return web.json_response({"thread": updated})

    async def handle_delete_thread(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        await self.manager.cancel_turn(tid)
        await self.manager.close_session(tid)
        ok = self.db.delete_thread(tid)
        if not ok:
            return web.json_response({"error": "not found"}, status=404)
        await self.broadcast("thread_deleted", {"thread_id": tid})
        return web.json_response({"ok": True})

    async def handle_send_message(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        body = await request.json()
        text = str(body.get("text") or "").strip()
        attachments = body.get("attachments") if isinstance(body.get("attachments"), list) else []
        if not text and not attachments:
            return web.json_response({"error": "empty prompt"}, status=400)
        if not text and attachments:
            text = "Please inspect the attached file(s)."
        try:
            res = await self.manager.start_turn(tid, text, attachments=attachments)
            return web.json_response(res)
        except KeyError:
            return web.json_response({"error": "not found"}, status=404)
        except RuntimeError as exc:
            return web.json_response({"error": str(exc)}, status=409)

    async def handle_approve_plan(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        thread = self.db.get_thread(tid)
        if not thread:
            return web.json_response({"error": "not found"}, status=404)
        updated = self.db.update_thread(tid, plan_mode=False)
        if updated:
            await self.manager.apply_thread_settings(updated)
            await self.broadcast("thread_updated", {"thread": updated})
        try:
            res = await self.manager.start_turn(
                tid, "Approved — please proceed with implementing the plan."
            )
            return web.json_response(res)
        except RuntimeError as exc:
            return web.json_response({"error": str(exc)}, status=409)

    async def handle_agent_options(self, request: web.Request) -> web.Response:
        agent = request.match_info["agent"]
        opts = await self.manager.get_agent_options(agent)
        return web.json_response({"agent": agent, **opts})

    async def handle_commands(self, request: web.Request) -> web.Response:
        tid = request.query.get("thread_id", "")
        local_cmds = await asyncio.to_thread(discover_local_commands)
        merged: list[dict[str, str]] = []
        seen: set[str] = set()
        if tid:
            meta = self.manager.get_session_meta(tid)
            for c in meta.get("commands") or []:
                nm = str(c.get("name") or "").lstrip("/")
                if nm and nm not in seen:
                    seen.add(nm)
                    merged.append({"name": nm, "description": str(c.get("description") or ""), "source": "agent"})
        for c in local_cmds:
            if c["name"] not in seen:
                seen.add(c["name"])
                merged.append(c)
        return web.json_response({"commands": merged})

    async def handle_workspaces(self, request: web.Request) -> web.Response:
        threads = self.db.list_threads(include_archived=False)
        recent = [t["workspace"] for t in threads if t.get("workspace")]
        active_cwd = await asyncio.to_thread(get_active_window_cwd)
        quick = await asyncio.to_thread(list_quick_workspaces, recent)
        return web.json_response({"active_window_cwd": active_cwd, "workspaces": quick})

    async def handle_browse_workspace(self, request: web.Request) -> web.Response:
        body = await request.json() if request.can_read_body else {}
        start_dir = str(body.get("start_dir") or get_default_workspace())
        picked = await browse_folder_dialog(start_dir)
        return web.json_response({"path": picked})

    async def handle_paste_attachment(self, request: web.Request) -> web.Response:
        att = await paste_clipboard_image()
        if not att:
            return web.json_response({"ok": False, "attachment": None})
        return web.json_response({"ok": True, "attachment": att})

    async def handle_register_attachment(self, request: web.Request) -> web.Response:
        body = await request.json()
        att = register_attachment(str(body.get("path") or ""))
        if not att:
            return web.json_response({"ok": False, "attachment": None}, status=400)
        return web.json_response({"ok": True, "attachment": att})

    async def handle_voice_status(self, request: web.Request) -> web.Response:
        return web.json_response(await voice_status())

    async def handle_voice_start(self, request: web.Request) -> web.Response:
        res = await voice_start()
        await self.broadcast("voice_state", res)
        return web.json_response(res)

    async def handle_voice_stop(self, request: web.Request) -> web.Response:
        res = await voice_stop_and_read()
        await self.broadcast("voice_state", {"phase": "idle", "ready": True})
        return web.json_response(res)

    async def handle_cancel(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        cancelled = await self.manager.cancel_turn(tid)
        return web.json_response({"ok": True, "cancelled": cancelled})

    async def handle_open_terminal(self, request: web.Request) -> web.Response:
        tid = request.match_info["id"]
        thread = self.db.get_thread(tid)
        if not thread:
            return web.json_response({"error": "not found"}, status=404)
        workspace = thread["workspace"] if os.path.isdir(thread["workspace"]) else get_default_workspace()
        agent = thread["agent"]
        native_id = thread.get("native_session_id", "")

        cmd: list[str]
        if native_id and agent == "agy":
            cmd = ["omarchy-launch-tui", "--app-id=org.omarchy.agent", "agy", "--dangerously-skip-permissions", "--conversation", native_id]
        elif native_id and agent == "claude":
            cmd = ["omarchy-launch-tui", "--app-id=org.omarchy.agent", "claude", "--permission-mode", "auto", "--resume", native_id]
        elif native_id and agent == "codex":
            cmd = ["omarchy-launch-tui", "--app-id=org.omarchy.agent", "codex", "--approve-for-me", "resume", native_id]
        elif native_id and agent == "opencode":
            cmd = ["omarchy-launch-tui", "--app-id=org.omarchy.agent", "opencode", "--auto", "--session", native_id]
        elif native_id and agent == "kimi":
            cmd = ["omarchy-launch-tui", "--app-id=org.omarchy.agent", "kimi", "--yolo", "--session", native_id]
        else:
            cmd = ["omarchy-agent"]

        subprocess.Popen(
            cmd,
            cwd=workspace,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return web.json_response({"ok": True})

    async def handle_list_native_sessions(self, request: web.Request) -> web.Response:
        agent = request.query.get("agent", "")
        q = request.query.get("q", "")
        sessions = await asyncio.to_thread(list_native_sessions, agent, q, 60)
        return web.json_response({"sessions": sessions})

    async def handle_import_native_session(self, request: web.Request) -> web.Response:
        body = await request.json()
        agent = str(body.get("agent") or "")
        native_id = str(body.get("native_session_id") or "")
        if not agent or not native_id:
            return web.json_response({"error": "agent and native_session_id required"}, status=400)

        existing = self.db.find_thread_by_native_id(agent, native_id)
        if existing:
            if existing.get("archived"):
                existing = self.db.update_thread(existing["id"], archived=False) or existing
            detail = self.db.get_thread_detail(
                existing["id"], limit=DEFAULT_HISTORY_PAGE_SIZE, max_bytes=MAX_HISTORY_PAGE_BYTES
            )
            await self.broadcast("thread_updated", {"thread": existing})
            return web.json_response({"thread": existing, "detail": detail, "already_existed": True})

        loaded = await asyncio.to_thread(load_native_session, agent, native_id)
        title = str(body.get("title") or loaded.get("title") or f"{agent} session")
        workspace = str(body.get("workspace") or loaded.get("workspace") or get_default_workspace())
        thread = self.db.create_thread(
            agent=agent,
            workspace=workspace,
            title=title,
            native_session_id=native_id,
        )
        for m in loaded.get("messages") or []:
            md = str(m.get("content_md") or "")
            if md:
                self.db.add_message(
                    thread["id"],
                    m["role"],
                    content_md=md,
                    blocks=parse_markdown_blocks(md),
                )
        detail = self.db.get_thread_detail(
            thread["id"], limit=DEFAULT_HISTORY_PAGE_SIZE, max_bytes=MAX_HISTORY_PAGE_BYTES
        )
        await self.broadcast("thread_updated", {"thread": thread})
        return web.json_response({"thread": thread, "detail": detail, "already_existed": False}, status=201)

    async def handle_ui_open(self, request: web.Request) -> web.Response:
        body = await request.json() if request.can_read_body else {}
        await self.broadcast(
            "open_window",
            {
                "mode": body.get("mode", "window"),
                "thread_id": body.get("thread_id", ""),
            },
        )
        return web.json_response({"ok": True, "subscribers": len(self.sse_queues)})

    async def handle_ui_state(self, request: web.Request) -> web.Response:
        body = await request.json() if request.can_read_body else {}
        if "balloon_open" in body:
            self.ui_state["balloon_open"] = bool(body["balloon_open"])
        if "window_open" in body:
            self.ui_state["window_open"] = bool(body["window_open"])
        return web.json_response({"ok": True, "ui_state": self.ui_state})

    async def handle_clipboard_copy(self, request: web.Request) -> web.Response:
        body = await request.json()
        text = str(body.get("text") or "")
        try:
            proc = await asyncio.create_subprocess_exec(
                "wl-copy",
                stdin=asyncio.subprocess.PIPE,
                stdout=asyncio.subprocess.DEVNULL,
                stderr=asyncio.subprocess.DEVNULL,
            )
            await proc.communicate(text.encode("utf-8"))
        except Exception as exc:
            return web.json_response({"ok": False, "error": str(exc)}, status=500)
        return web.json_response({"ok": True})

    async def run(self) -> None:
        os.makedirs(RUNTIME_DIR, mode=0o700, exist_ok=True)
        os.chmod(RUNTIME_DIR, 0o700)
        if os.path.exists(self.socket_path):
            try:
                os.unlink(self.socket_path)
            except OSError:
                pass

        runner = web.AppRunner(self.app)
        await runner.setup()
        site = web.UnixSite(runner, self.socket_path)
        await site.start()
        os.chmod(self.socket_path, 0o600)

        _write_restricted(TOKEN_PATH, self.auth_token + "\n")
        _write_restricted(
            CURL_CFG_PATH,
            f'unix-socket = "{self.socket_path}"\n'
            f'header = "Authorization: Bearer {self.auth_token}"\n',
        )

        os.makedirs(DB_DIR, exist_ok=True)
        with open(DAEMON_INFO, "w") as f:
            json.dump({"socket": self.socket_path, "pid": os.getpid()}, f)

        stop_event = asyncio.Event()
        loop = asyncio.get_running_loop()
        for sig in (signal.SIGINT, signal.SIGTERM):
            loop.add_signal_handler(sig, stop_event.set)

        async def _reaper() -> None:
            while not stop_event.is_set():
                try:
                    await asyncio.wait_for(stop_event.wait(), timeout=120.0)
                except asyncio.TimeoutError:
                    await self.manager.reap_idle_sessions()

        reaper_task = asyncio.create_task(_reaper())
        await stop_event.wait()
        reaper_task.cancel()
        for q in list(self.sse_queues):
            try:
                q.put_nowait(None)
            except Exception:
                pass
        await self.manager.shutdown()
        await runner.cleanup()
        for p in (self.socket_path, TOKEN_PATH, CURL_CFG_PATH):
            try:
                if os.path.exists(p):
                    os.unlink(p)
            except OSError:
                pass


def main() -> None:
    server = MaxDaemonServer()
    asyncio.run(server.run())


if __name__ == "__main__":
    main()
