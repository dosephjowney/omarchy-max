"""Safe Markdown -> structured JSON blocks + Pygments syntax highlighting.

Produces structured blocks for QML without passing raw untrusted HTML or image
tags into RichText sinks. Styled code HTML is synthesized strictly from
html.escape() + validated hex colors from fixed light/dark palettes.
"""
from __future__ import annotations

import html
from typing import Any

from markdown_it import MarkdownIt
from pygments import lex
from pygments.lexers import TextLexer, get_lexer_by_name
from pygments.token import Comment, Error, Generic, Keyword, Literal, Name, Number, Operator, String

_MD = MarkdownIt("commonmark", {"html": False, "breaks": True})

_LIGHT_COLORS = {
    "kw": "#7b1fa2",
    "str": "#1b7a2e",
    "num": "#c04000",
    "com": "#6e747c",
    "fn": "#0b4f9c",
    "cls": "#8a4b00",
    "op": "#3a3f47",
    "err": "#c62828",
    "base": "#181a1f",
}

_DARK_COLORS = {
    "kw": "#d49bff",
    "str": "#8ef5b4",
    "num": "#ffbb66",
    "com": "#7c8694",
    "fn": "#7dc4ff",
    "cls": "#ffd580",
    "op": "#b8c0cc",
    "err": "#ff7b72",
    "base": "#e6edf3",
}


def _token_bucket(ttype: Any) -> str:
    if ttype in Comment:
        return "com"
    if ttype in String or ttype in Literal.String:
        return "str"
    if ttype in Number or ttype in Literal.Number:
        return "num"
    if ttype in Keyword:
        return "kw"
    if ttype in Name.Function or ttype in Name.Builtin:
        return "fn"
    if ttype in Name.Class or ttype in Name.Namespace:
        return "cls"
    if ttype in Operator:
        return "op"
    if ttype in Error or ttype in Generic.Deleted:
        return "err"
    return "base"


def _highlight_code(code: str, lang: str) -> tuple[str, str]:
    try:
        lexer = get_lexer_by_name(lang.strip(), stripall=False) if lang.strip() else TextLexer()
    except Exception:
        lexer = TextLexer()

    light_parts: list[str] = []
    dark_parts: list[str] = []
    # Cap syntax lexing work for huge outputs while keeping raw code intact
    sample = code if len(code) <= 24000 else (code[:24000] + "\n… (truncated preview)")
    for ttype, value in lex(sample, lexer):
        escaped = html.escape(value, quote=False).replace("\n", "<br>")
        bucket = _token_bucket(ttype)
        if bucket == "base":
            light_parts.append(escaped)
            dark_parts.append(escaped)
        else:
            light_parts.append(f'<font color="{_LIGHT_COLORS[bucket]}">{escaped}</font>')
            dark_parts.append(f'<font color="{_DARK_COLORS[bucket]}">{escaped}</font>')

    return "".join(light_parts), "".join(dark_parts)


def _inline_to_plain(token: Any) -> str:
    if not token.children:
        return token.content or ""
    parts: list[str] = []
    for child in token.children:
        if child.type in ("text", "code_inline"):
            if child.type == "code_inline":
                parts.append(f"`{child.content}`")
            else:
                parts.append(child.content)
        elif child.type in ("softbreak", "hardbreak"):
            parts.append("\n")
        elif child.type == "image":
            alt = child.content or "image"
            parts.append(f"[{alt}]")
    return "".join(parts)


def parse_markdown_blocks(markdown_text: str) -> list[dict[str, Any]]:
    text = (markdown_text or "").strip("\n")
    if not text.strip():
        return []

    tokens = _MD.parse(text)
    blocks: list[dict[str, Any]] = []
    i = 0
    n = len(tokens)

    while i < n:
        tok = tokens[i]
        t = tok.type

        if t == "heading_open":
            level = int(tok.tag[1]) if len(tok.tag) == 2 and tok.tag[1].isdigit() else 2
            content = ""
            if i + 1 < n and tokens[i + 1].type == "inline":
                content = _inline_to_plain(tokens[i + 1])
            blocks.append({"type": "heading", "level": level, "text": content})
            i += 3
            continue

        if t == "paragraph_open":
            content = ""
            if i + 1 < n and tokens[i + 1].type == "inline":
                content = _inline_to_plain(tokens[i + 1])
            if content:
                blocks.append({"type": "paragraph", "text": content})
            i += 3
            continue

        if t in ("fence", "code_block"):
            lang = (tok.info or "").strip().split()[0] if tok.info else ""
            raw = (tok.content or "").rstrip("\n")
            light_html, dark_html = _highlight_code(raw, lang)
            blocks.append(
                {
                    "type": "code",
                    "lang": lang or "text",
                    "code": raw,
                    "light_html": light_html,
                    "dark_html": dark_html,
                }
            )
            i += 1
            continue

        if t in ("bullet_list_open", "ordered_list_open"):
            ordered = t == "ordered_list_open"
            close_type = "ordered_list_close" if ordered else "bullet_list_close"
            items: list[str] = []
            depth = 1
            i += 1
            cur_item: list[str] = []
            while i < n and depth > 0:
                sub = tokens[i]
                if sub.type in ("bullet_list_open", "ordered_list_open"):
                    depth += 1
                elif sub.type in ("bullet_list_close", "ordered_list_close"):
                    depth -= 1
                    if depth == 0 and sub.type == close_type:
                        break
                elif sub.type == "list_item_open" and depth == 1:
                    cur_item = []
                elif sub.type == "list_item_close" and depth == 1:
                    joined = "\n".join(p for p in cur_item if p).strip()
                    if joined:
                        items.append(joined)
                    cur_item = []
                elif sub.type == "inline":
                    txt = _inline_to_plain(sub).strip()
                    if txt:
                        cur_item.append(("  " * (depth - 1)) + txt)
                elif sub.type in ("fence", "code_block"):
                    cur_item.append(sub.content.rstrip("\n"))
                i += 1
            if items:
                blocks.append({"type": "list", "ordered": ordered, "items": items})
            i += 1
            continue

        if t == "blockquote_open":
            q_parts: list[str] = []
            depth = 1
            i += 1
            while i < n and depth > 0:
                sub = tokens[i]
                if sub.type == "blockquote_open":
                    depth += 1
                elif sub.type == "blockquote_close":
                    depth -= 1
                    if depth == 0:
                        break
                elif sub.type == "inline":
                    txt = _inline_to_plain(sub).strip()
                    if txt:
                        q_parts.append(txt)
                i += 1
            if q_parts:
                blocks.append({"type": "quote", "text": "\n".join(q_parts)})
            i += 1
            continue

        if t == "hr":
            blocks.append({"type": "hr"})
            i += 1
            continue

        i += 1

    if not blocks and text.strip():
        blocks.append({"type": "paragraph", "text": text})
    return blocks
