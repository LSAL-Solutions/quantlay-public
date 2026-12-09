"""The Desk relay (docs/backend/session-service.md §6, rebuilt): a reader's question to the agent server, its answer
streamed back as the app's events.

The agent server sees a visitor id (an HMAC of the reader's owner string), never the account or device id, and never
an Auth0 token. Its LangGraph stream (messages-tuple) becomes the app's events: thread, status (Thinking), text
deltas, retract (words given up for a tool call), tool_call / tool_result (outputs never leave the server), done or
error. A reader who leaves cancels the run.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import re
import uuid
from collections.abc import AsyncIterator
from dataclasses import dataclass, field

import httpx

GAME = re.compile(r"^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$")
NOTE_KEY = re.compile(r"^[a-z_]{1,32}$")
MENTION = re.compile(r"@\[([^\]]{1,80})\]\((player|team|game|coach|member|desk):([^)\s]{1,80})\)")
LABELS = {
    "write_todos": "Planning",
    "read_file": "Reading its notes",
    "ls": "Reading its notes",
    "glob": "Reading its notes",
    "grep": "Reading its notes",
    "write_file": "Taking notes",
    "edit_file": "Taking notes",
    "task": "Asking a helper",
}
MAX_IMAGE = 4_000_000


class DeskRefusal(Exception):
    def __init__(self, code: str, detail: str) -> None:
        super().__init__(code)
        self.code, self.detail = code, detail

    def event(self) -> dict:
        return {"type": "error", "refusal": self.code, "detail": self.detail}


@dataclass(frozen=True, slots=True)
class Question:
    """What the reader asked, as the model reads it: the page's context lines, then their words."""

    content: object
    thread: str | None

    @classmethod
    def of(cls, body: dict) -> Question:
        message = body.get("message") if isinstance(body.get("message"), dict) else {"text": body.get("text")}
        words = str(message.get("text") or "")
        lines = []
        game = message.get("game_id")
        if isinstance(game, str) and GAME.match(game):
            lines.append(f"[Game on the page: {game}]")
        scope = str(message.get("scope") or "").strip()[:300]
        if scope:
            lines.append(f"[On the page: {scope}]")
        notes = message.get("notes") if isinstance(message.get("notes"), dict) else {}
        kept = [f"{k}={str(v)[:200]}" for k, v in list(notes.items()) if NOTE_KEY.match(str(k))][:16]
        if kept:
            lines.append(f"[Reader notes: {'; '.join(kept)}]")
        mentions = MENTION.findall(words)[:12]
        if mentions:
            lines.append("[Mentioned: " + "; ".join(f"{kind} {ident} {label}" for label, kind, ident in mentions) + "]")
            words = MENTION.sub(lambda m: m.group(1), words)
        text = "\n".join([*lines, words])
        if not 1 <= len(text) <= 8000 or not words.strip():
            raise DeskRefusal("INVALID_MESSAGE", "A question is 1 to 8000 characters")
        image = message.get("image_data_uri")
        content: object = text
        if image is not None:
            if not isinstance(image, str) or not image.startswith("data:image/") or len(image) > MAX_IMAGE:
                raise DeskRefusal("INVALID_IMAGE", "An image is a data:image/ URI of at most 4,000,000 characters")
            content = [{"type": "text", "text": text}, {"type": "image_url", "image_url": {"url": image}}]
        thread = body.get("thread_id")
        try:
            thread = str(uuid.UUID(str(thread))) if thread else None
        except ValueError:
            thread = None
        return cls(content, thread)


@dataclass
class _Turn:
    """What the answer has shown so far, to turn the stream's chunks into the app's events."""

    words: list[str] = field(default_factory=list)
    calls: dict[str, str] = field(default_factory=dict)
    pending: dict[int, dict] = field(default_factory=dict)
    thinking: bool = False
    called: bool = False
    run_id: str | None = None
    finished: bool = False


class Desk:
    def __init__(self, url: str, key: str, agent: str, http: httpx.AsyncClient | None = None) -> None:
        self._url, self._key, self.agent = url.rstrip("/"), key, agent
        self._http = http or httpx.AsyncClient(timeout=httpx.Timeout(600.0, connect=15.0))

    @property
    def configured(self) -> bool:
        return bool(self._url and self._key and self.agent)

    def _headers(self, owner: str) -> dict:
        visitor = hmac.new(self._key.encode(), f"desk-visitor:{owner}".encode(), hashlib.sha256).hexdigest()[:32]
        return {"Authorization": f"Bearer {self._key}", "X-Visitor-Id": visitor}

    async def ask(self, owner: str, question: Question) -> AsyncIterator[dict]:
        """The app's events for one question; the caller stops iterating when the reader leaves (the run is
        cancelled then)."""
        headers = self._headers(owner)
        thread = question.thread
        turn = _Turn()
        try:
            thread = thread or await self._thread(headers)
            for attempt in (0, 1):
                body = {
                    "assistant_id": self.agent,
                    "input": {"messages": [{"role": "user", "content": question.content}]},
                    "stream_mode": ["messages-tuple"],
                    "multitask_strategy": "interrupt",
                    "if_not_exists": "create",
                    "metadata": {"surface": "desk"},
                }
                async with self._http.stream(
                    "POST", f"{self._url}/threads/{thread}/runs/stream", json=body, headers=headers
                ) as response:
                    if response.status_code == 404 and attempt == 0 and question.thread:
                        thread = await self._thread(headers)  # another reader's thread: a new one
                        continue
                    if response.status_code != 200:
                        yield _http_error(response.status_code, await response.aread())
                        return
                    yield {"type": "thread", "thread_id": thread, "arm": self.agent}
                    ended = False
                    async for event, data in _sse(response):
                        for out in self._translate(turn, event, data):
                            if out.get("type") in ("done", "error"):
                                ended = True
                            yield out
                        if ended:
                            return
                    yield {"type": "error", "refusal": "DESK_UNREACHABLE", "detail": "The Desk's answer was cut off"}
                    return
        except DeskRefusal as refusal:
            yield refusal.event()
        except httpx.HTTPError:
            yield {"type": "error", "refusal": "DESK_UNREACHABLE", "detail": "The Desk could not be reached"}
        finally:
            if turn.run_id is not None and not turn.finished:
                try:
                    await self._http.post(
                        f"{self._url}/threads/{thread}/runs/{turn.run_id}/cancel", headers=headers, timeout=10.0
                    )
                except httpx.HTTPError:
                    pass

    async def _thread(self, headers: dict) -> str:
        response = await self._http.post(
            f"{self._url}/threads", json={"metadata": {"surface": "desk"}}, headers=headers, timeout=15.0
        )
        if response.status_code != 200:
            raise DeskRefusal(f"HTTP_{response.status_code}", "The Desk could not start a conversation")
        return response.json()["thread_id"]

    def _translate(self, turn: _Turn, event: str, data) -> list[dict]:
        if event == "metadata" and isinstance(data, dict):
            turn.run_id = data.get("run_id")
            return []
        if event == "end":
            turn.finished = True
            return [{"type": "done", "text": "".join(turn.words), "follow_ups": [], "ungrounded": False}]
        if event == "error":
            message = data.get("message") or data.get("error") if isinstance(data, dict) else str(data)
            turn.finished = True
            return [{"type": "error", "refusal": "DESK_FAILED", "detail": str(message)[:200]}]
        if event == "input.requested":
            turn.finished = True
            return [
                {"type": "error", "refusal": "DESK_PAUSED", "detail": "The Desk paused for a step it cannot take here"}
            ]
        if event != "messages":
            return []
        if isinstance(data, list) and len(data) == 2 and data[0] == "messages":
            data = data[1]
        if not (isinstance(data, list) and len(data) == 2):
            return []
        chunk, meta = data
        if not isinstance(chunk, dict) or not isinstance(meta, dict):
            return []
        if meta.get("lc_agent_name") not in (None, self.agent):
            return []
        out: list[dict] = []
        kind = chunk.get("type")
        if kind == "tool":
            call = chunk.get("tool_call_id")
            if call in turn.calls:
                out.append(
                    {
                        "type": "tool_result",
                        "id": call,
                        "name": turn.calls[call],
                        "status": "error" if chunk.get("status") == "error" else "ok",
                        "result": None,
                    }
                )
            return out
        if kind not in ("AIMessageChunk", "ai") or meta.get("langgraph_node") != "model":
            return out
        if kind == "ai" and turn.words and not chunk.get("tool_calls"):
            return out  # the whole message after its streamed chunks
        if _reasoning(chunk):
            if not turn.thinking:
                turn.thinking = True
                out.append({"type": "status", "label": "Thinking"})
        for part in chunk.get("tool_call_chunks") or chunk.get("tool_calls") or []:
            index = part.get("index", 0)
            pending = turn.pending.setdefault(index, {})
            pending.update({k: v for k, v in part.items() if k in ("id", "name") and v})
            if pending.get("id") and pending.get("name") and pending["id"] not in turn.calls:
                if not turn.called and turn.words:
                    out.append({"type": "retract"})
                    turn.words.clear()
                turn.called = True
                turn.calls[pending["id"]] = pending["name"]
                out.append(
                    {
                        "type": "tool_call",
                        "id": pending["id"],
                        "name": pending["name"],
                        "args": {},
                        "label": LABELS.get(pending["name"], pending["name"].replace("_", " ")),
                    }
                )
        text = _text(chunk)
        if text and not turn.called:
            turn.thinking = False
            turn.words.append(text)
            out.append({"type": "text", "delta": text})
        elif text and turn.called:
            # words after the tools: a new stretch of the answer
            turn.called = False
            turn.pending.clear()
            turn.words.append(text)
            out.append({"type": "text", "delta": text})
        return out


def _reasoning(chunk: dict) -> bool:
    extra = chunk.get("additional_kwargs") or {}
    if extra.get("reasoning_content") or extra.get("reasoning"):
        return True
    content = chunk.get("content")
    return isinstance(content, list) and any(
        isinstance(b, dict) and b.get("type") in ("reasoning", "thinking") for b in content
    )


def _text(chunk: dict) -> str:
    content = chunk.get("content")
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "".join(b.get("text", "") for b in content if isinstance(b, dict) and b.get("type") == "text")
    return ""


def _http_error(status: int, raw: bytes) -> dict:
    try:
        body = json.loads(raw)
    except ValueError:
        body = {}
    code = str(body.get("code") or f"HTTP_{status}").upper()
    return {"type": "error", "refusal": code, "detail": str(body.get("message") or "")[:200]}


async def _sse(response: httpx.Response) -> AsyncIterator[tuple[str, object]]:
    """(event, data) frames from a server-sent event stream."""
    event, data = "message", []
    async for line in response.aiter_lines():
        if line == "":
            if data:
                raw = "\n".join(data)
                try:
                    yield event, json.loads(raw)
                except ValueError:
                    yield event, raw
            event, data = "message", []
        elif line.startswith("event:"):
            event = line[6:].strip()
        elif line.startswith("data:"):
            data.append(line[5:].lstrip())
