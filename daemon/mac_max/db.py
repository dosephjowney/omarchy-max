"""SQLite conversation, message, and tool-call store for Max."""
from __future__ import annotations

import json
import os
import sqlite3
import time
import uuid
from typing import Any

DB_DIR = os.path.expanduser("~/.local/state/omarchy/mac-max")
DB_PATH = os.path.join(DB_DIR, "max.db")


class MaxDB:
    def __init__(self, path: str = DB_PATH) -> None:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.path = path
        self.conn = sqlite3.connect(path, check_same_thread=False)
        self.conn.row_factory = sqlite3.Row
        self.conn.execute("PRAGMA journal_mode=WAL;")
        self.conn.execute("PRAGMA foreign_keys=ON;")
        self._init_schema()

    def _init_schema(self) -> None:
        self.conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS threads (
                id TEXT PRIMARY KEY,
                title TEXT NOT NULL,
                agent TEXT NOT NULL,
                native_session_id TEXT NOT NULL DEFAULT '',
                workspace TEXT NOT NULL,
                model TEXT NOT NULL DEFAULT '',
                effort TEXT NOT NULL DEFAULT '',
                plan_mode INTEGER NOT NULL DEFAULT 0,
                pinned INTEGER NOT NULL DEFAULT 0,
                archived INTEGER NOT NULL DEFAULT 0,
                status TEXT NOT NULL DEFAULT 'idle',
                unread INTEGER NOT NULL DEFAULT 0,
                last_error TEXT NOT NULL DEFAULT '',
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS messages (
                id TEXT PRIMARY KEY,
                thread_id TEXT NOT NULL REFERENCES threads(id) ON DELETE CASCADE,
                role TEXT NOT NULL,
                content_md TEXT NOT NULL DEFAULT '',
                blocks_json TEXT NOT NULL DEFAULT '[]',
                thought_text TEXT NOT NULL DEFAULT '',
                attachments_json TEXT NOT NULL DEFAULT '[]',
                exit_code INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS tool_calls (
                id TEXT PRIMARY KEY,
                thread_id TEXT NOT NULL REFERENCES threads(id) ON DELETE CASCADE,
                message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
                tool_call_id TEXT NOT NULL,
                kind TEXT NOT NULL DEFAULT 'other',
                title TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'in_progress',
                input_text TEXT NOT NULL DEFAULT '',
                output_text TEXT NOT NULL DEFAULT '',
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                UNIQUE(thread_id, message_id, tool_call_id)
            );

            CREATE INDEX IF NOT EXISTS idx_messages_thread ON messages(thread_id, created_at);
            CREATE INDEX IF NOT EXISTS idx_messages_thread_cursor ON messages(thread_id, created_at, id);
            CREATE INDEX IF NOT EXISTS idx_tools_msg ON tool_calls(message_id, created_at);
            """
        )
        # On daemon startup, reset any stale 'running' thread status from a prior crash
        self.conn.execute("UPDATE threads SET status = 'idle' WHERE status = 'running'")
        self.conn.commit()

    @staticmethod
    def _thread_dict(row: sqlite3.Row) -> dict[str, Any]:
        d = dict(row)
        d["plan_mode"] = bool(d["plan_mode"])
        d["pinned"] = bool(d["pinned"])
        d["archived"] = bool(d["archived"])
        d["unread"] = bool(d["unread"])
        return d

    def list_threads(
        self, query: str = "", include_archived: bool = False, limit: int = 100
    ) -> list[dict[str, Any]]:
        safe_limit = max(1, min(int(limit), 200))
        params: list[Any] = []
        where: list[str] = []
        if not include_archived:
            where.append("t.archived = 0")
        q = query.strip()
        if q:
            like = f"%{q}%"
            where.append(
                "(t.title LIKE ? OR t.workspace LIKE ? OR EXISTS ("
                "SELECT 1 FROM messages m WHERE m.thread_id = t.id AND m.content_md LIKE ?"
                "))"
            )
            params.extend([like, like, like])
        clause = f"WHERE {' AND '.join(where)}" if where else ""
        sql = f"""
            SELECT t.*
            FROM threads t
            {clause}
            ORDER BY t.pinned DESC, t.updated_at DESC
            LIMIT ?
        """
        params.append(safe_limit)
        rows = self.conn.execute(sql, params).fetchall()
        return [self._thread_dict(r) for r in rows]

    def get_thread(self, thread_id: str) -> dict[str, Any] | None:
        row = self.conn.execute("SELECT * FROM threads WHERE id = ?", (thread_id,)).fetchone()
        return self._thread_dict(row) if row else None

    def find_thread_by_native_id(self, agent: str, native_session_id: str) -> dict[str, Any] | None:
        if not native_session_id:
            return None
        row = self.conn.execute(
            "SELECT * FROM threads WHERE agent = ? AND native_session_id = ? LIMIT 1",
            (agent, native_session_id),
        ).fetchone()
        return self._thread_dict(row) if row else None

    def create_thread(
        self,
        agent: str,
        workspace: str,
        title: str = "New Chat",
        native_session_id: str = "",
        model: str = "",
        effort: str = "",
        plan_mode: bool = False,
    ) -> dict[str, Any]:
        now = time.time()
        tid = uuid.uuid4().hex[:12]
        self.conn.execute(
            """
            INSERT INTO threads (
                id, title, agent, native_session_id, workspace,
                model, effort, plan_mode, pinned, archived,
                status, unread, last_error, created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, 0, 'idle', 0, '', ?, ?)
            """,
            (
                tid,
                title or "New Chat",
                agent,
                native_session_id,
                workspace,
                model,
                effort,
                1 if plan_mode else 0,
                now,
                now,
            ),
        )
        self.conn.commit()
        return self.get_thread(tid)  # type: ignore[return-value]

    def update_thread(self, thread_id: str, **fields: Any) -> dict[str, Any] | None:
        allowed = {
            "title",
            "agent",
            "native_session_id",
            "workspace",
            "model",
            "effort",
            "plan_mode",
            "pinned",
            "archived",
            "status",
            "unread",
            "last_error",
            "updated_at",
        }
        updates: dict[str, Any] = {}
        for k, v in fields.items():
            if k not in allowed:
                continue
            if k in ("plan_mode", "pinned", "archived", "unread"):
                updates[k] = 1 if v else 0
            else:
                updates[k] = v
        if not updates:
            return self.get_thread(thread_id)
        if "updated_at" not in updates and any(
            k in updates for k in ("title", "status", "native_session_id", "agent", "workspace")
        ):
            updates["updated_at"] = time.time()
        sets = ", ".join(f"{k} = ?" for k in updates)
        vals = list(updates.values()) + [thread_id]
        self.conn.execute(f"UPDATE threads SET {sets} WHERE id = ?", vals)
        self.conn.commit()
        return self.get_thread(thread_id)

    def delete_thread(self, thread_id: str) -> bool:
        cur = self.conn.execute("DELETE FROM threads WHERE id = ?", (thread_id,))
        self.conn.commit()
        return cur.rowcount > 0

    def add_message(
        self,
        thread_id: str,
        role: str,
        content_md: str = "",
        blocks: list[dict[str, Any]] | None = None,
        thought_text: str = "",
        attachments: list[dict[str, Any]] | None = None,
        exit_code: int = 0,
    ) -> dict[str, Any]:
        now = time.time()
        mid = uuid.uuid4().hex[:12]
        self.conn.execute(
            """
            INSERT INTO messages (
                id, thread_id, role, content_md, blocks_json,
                thought_text, attachments_json, exit_code, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                mid,
                thread_id,
                role,
                content_md,
                json.dumps(blocks or []),
                thought_text,
                json.dumps(attachments or []),
                exit_code,
                now,
            ),
        )
        self.conn.execute("UPDATE threads SET updated_at = ? WHERE id = ?", (now, thread_id))
        self.conn.commit()
        return {
            "id": mid,
            "thread_id": thread_id,
            "role": role,
            "content_md": content_md,
            "blocks": blocks or [],
            "thought_text": thought_text,
            "attachments": attachments or [],
            "exit_code": exit_code,
            "tool_calls": [],
            "created_at": now,
        }

    def update_message(
        self,
        message_id: str,
        *,
        role: str | None = None,
        content_md: str | None = None,
        blocks: list[dict[str, Any]] | None = None,
        thought_text: str | None = None,
        exit_code: int | None = None,
    ) -> None:
        sets: list[str] = []
        vals: list[Any] = []
        if role is not None:
            sets.append("role = ?")
            vals.append(role)
        if content_md is not None:
            sets.append("content_md = ?")
            vals.append(content_md)
        if blocks is not None:
            sets.append("blocks_json = ?")
            vals.append(json.dumps(blocks))
        if thought_text is not None:
            sets.append("thought_text = ?")
            vals.append(thought_text)
        if exit_code is not None:
            sets.append("exit_code = ?")
            vals.append(exit_code)
        if not sets:
            return
        vals.append(message_id)
        self.conn.execute(f"UPDATE messages SET {', '.join(sets)} WHERE id = ?", vals)
        self.conn.commit()

    def upsert_tool_call(
        self,
        thread_id: str,
        message_id: str,
        tool_call_id: str,
        *,
        kind: str | None = None,
        title: str | None = None,
        status: str | None = None,
        input_text: str | None = None,
        output_text: str | None = None,
    ) -> dict[str, Any]:
        now = time.time()
        existing = self.conn.execute(
            """
            SELECT * FROM tool_calls
            WHERE thread_id = ? AND message_id = ? AND tool_call_id = ?
            """,
            (thread_id, message_id, tool_call_id),
        ).fetchone()
        if existing:
            new_kind = kind if kind else existing["kind"]
            new_title = title if title else existing["title"]
            new_status = status if status else existing["status"]
            new_in = input_text if input_text else existing["input_text"]
            new_out = output_text if output_text else existing["output_text"]
            self.conn.execute(
                """
                UPDATE tool_calls
                SET kind = ?, title = ?, status = ?, input_text = ?, output_text = ?, updated_at = ?
                WHERE id = ?
                """,
                (new_kind, new_title, new_status, new_in, new_out, now, existing["id"]),
            )
            self.conn.commit()
            return {
                "id": existing["id"],
                "thread_id": thread_id,
                "message_id": message_id,
                "tool_call_id": tool_call_id,
                "kind": new_kind,
                "title": new_title,
                "status": new_status,
                "input_text": new_in,
                "output_text": new_out,
                "created_at": existing["created_at"],
                "updated_at": now,
            }

        row_id = uuid.uuid4().hex[:12]
        self.conn.execute(
            """
            INSERT INTO tool_calls (
                id, thread_id, message_id, tool_call_id,
                kind, title, status, input_text, output_text,
                created_at, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                row_id,
                thread_id,
                message_id,
                tool_call_id,
                kind or "other",
                title or "Tool",
                status or "in_progress",
                input_text or "",
                output_text or "",
                now,
                now,
            ),
        )
        self.conn.commit()
        return {
            "id": row_id,
            "thread_id": thread_id,
            "message_id": message_id,
            "tool_call_id": tool_call_id,
            "kind": kind or "other",
            "title": title or "Tool",
            "status": status or "in_progress",
            "input_text": input_text or "",
            "output_text": output_text or "",
            "created_at": now,
            "updated_at": now,
        }

    @staticmethod
    def _bound_str(value: str, max_chars: int) -> str:
        if len(value) <= max_chars:
            return value
        return value[:max_chars] + "\n… [truncated]"

    def get_thread_detail(
        self,
        thread_id: str,
        *,
        limit: int = 30,
        before_created_at: float | None = None,
        before_id: str = "",
        max_bytes: int = 384 * 1024,
    ) -> dict[str, Any] | None:
        thread = self.get_thread(thread_id)
        if not thread:
            return None

        safe_limit = max(1, min(int(limit), 100))
        total_row = self.conn.execute(
            "SELECT COUNT(*) AS cnt FROM messages WHERE thread_id = ?",
            (thread_id,),
        ).fetchone()
        total_messages = int(total_row["cnt"]) if total_row else 0

        if before_created_at is not None and before_id:
            msg_rows = self.conn.execute(
                """
                SELECT * FROM messages
                WHERE thread_id = ?
                  AND (created_at < ? OR (created_at = ? AND id < ?))
                ORDER BY created_at DESC, id DESC
                LIMIT ?
                """,
                (thread_id, before_created_at, before_created_at, before_id, safe_limit + 1),
            ).fetchall()
        elif before_created_at is not None:
            msg_rows = self.conn.execute(
                """
                SELECT * FROM messages
                WHERE thread_id = ? AND created_at < ?
                ORDER BY created_at DESC, id DESC
                LIMIT ?
                """,
                (thread_id, before_created_at, safe_limit + 1),
            ).fetchall()
        else:
            msg_rows = self.conn.execute(
                """
                SELECT * FROM messages
                WHERE thread_id = ?
                ORDER BY created_at DESC, id DESC
                LIMIT ?
                """,
                (thread_id, safe_limit + 1),
            ).fetchall()

        has_more = len(msg_rows) > safe_limit
        if has_more:
            msg_rows = msg_rows[:safe_limit]

        msg_ids = [str(r["id"]) for r in msg_rows]
        tools_by_msg: dict[str, list[dict[str, Any]]] = {}
        if msg_ids:
            placeholders = ",".join("?" for _ in msg_ids)
            tool_rows = self.conn.execute(
                f"SELECT * FROM tool_calls WHERE message_id IN ({placeholders}) ORDER BY created_at ASC",
                msg_ids,
            ).fetchall()
            for tr in tool_rows:
                td = dict(tr)
                td["input_text"] = self._bound_str(str(td.get("input_text") or ""), 4096)
                td["output_text"] = self._bound_str(str(td.get("output_text") or ""), 6144)
                tools_by_msg.setdefault(td["message_id"], []).append(td)

        # Pack newest-to-oldest within the byte budget so responses never exceed client limits.
        selected_desc: list[dict[str, Any]] = []
        used_bytes = 2048
        for idx, mr in enumerate(msg_rows):
            md = dict(mr)
            try:
                blocks = json.loads(md.pop("blocks_json", "[]") or "[]")
            except Exception:
                blocks = []
            try:
                attachments = json.loads(md.pop("attachments_json", "[]") or "[]")
            except Exception:
                attachments = []
            md["thought_text"] = self._bound_str(str(md.get("thought_text") or ""), 4096)
            md["blocks"] = blocks
            md["attachments"] = attachments
            md["tool_calls"] = tools_by_msg.get(md["id"], [])

            encoded_len = len(json.dumps(md, ensure_ascii=False).encode("utf-8"))
            if encoded_len > max_bytes:
                # Single oversized message: strip heavy pre-rendered blocks/tool payloads to fit.
                md["blocks"] = []
                md["tool_calls"] = [
                    {
                        "id": tc.get("id", ""),
                        "tool_call_id": tc.get("tool_call_id", ""),
                        "kind": tc.get("kind", "other"),
                        "title": tc.get("title", "Tool"),
                        "status": tc.get("status", "completed"),
                        "input_text": "",
                        "output_text": "",
                    }
                    for tc in md["tool_calls"][:24]
                ]
                md["content_md"] = self._bound_str(
                    str(md.get("content_md") or ""), max(4096, max_bytes // 4)
                )
                encoded_len = len(json.dumps(md, ensure_ascii=False).encode("utf-8"))

            if selected_desc and (used_bytes + encoded_len > max_bytes):
                has_more = True
                break
            selected_desc.append(md)
            used_bytes += encoded_len

        messages = list(reversed(selected_desc))
        return {
            "thread": thread,
            "messages": messages,
            "total_messages": total_messages,
            "has_more": has_more,
            "oldest_id": messages[0]["id"] if messages else "",
            "oldest_created_at": messages[0]["created_at"] if messages else 0.0,
        }
