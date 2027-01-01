#!/usr/bin/env python3
"""Loopback fake Hermes Agent API for the clean-install harness.

The installed app is pointed at this server on 127.0.0.1:8642 (the app's
default Hermes URL). The fake implements only the endpoints the app calls while
setting up and sending one chat turn: health, model discovery, session
creation, the streamed chat turn, and transcript reads. Every request is
appended to a JSONL log so the harness can prove the app really reached the
chat and really sent a user message to a model.

It never listens on a non-loopback interface and never leaves 127.0.0.1.

Usage:
  python3 fake_hermes.py --log requests.jsonl [--expect-message "hello"] \
      [--reply "fake reply"] [--port 8642] [--timeout 120]

Exit codes:
  0  the expected chat turn was received and answered (or no --expect-message)
  1  timed out before the expected turn
  2  usage / bind error
"""

from __future__ import annotations

import argparse
import json
import os
import threading
import sys
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse

STATE = {
    "log_path": "",
    "expect_message": None,
    "reply": "Fake Hermes reply.",
    "turns": 0,
    "started": time.time(),
}


def _log(record: dict) -> None:
    line = json.dumps(record, separators=(",", ":"), sort_keys=True)
    print(line, flush=True)
    if STATE["log_path"]:
        with open(STATE["log_path"], "a", encoding="utf-8") as fh:
            fh.write(line + "\n")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    # Helpers -------------------------------------------------------------

    def _send_json(self, body: dict, status: int = 200) -> None:
        payload = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def _read_body(self) -> bytes:
        length = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(length) if length else b""

    def _record(self, extra: dict) -> dict:
        parsed = urlparse(self.path)
        record = {
            "method": self.command,
            "path": parsed.path,
            "query": parsed.query,
            "has_auth_header": bool(self.headers.get("Authorization")),
            "content_type": self.headers.get("Content-Type", ""),
            "ts": round(time.time(), 3),
            **extra,
        }
        _log(record)
        return record

    def log_message(self, format, *args):  # noqa: A003 - silence default logging
        _log({"method": "log", "path": format % args, "ts": round(time.time(), 3)})

    # Routes -------------------------------------------------------------

    def do_GET(self) -> None:  # noqa: N802 - BaseHTTPRequestHandler API
        path = urlparse(self.path).path
        if path == "/health":
            self._record({"kind": "health"})
            self._send_json({"status": "ok"})
            return
        if path in ("/v1/models", "/models"):
            self._record({"kind": "models"})
            self._send_json(
                {
                    "object": "list",
                    "data": [
                        {
                            "id": "hermes-agent",
                            "object": "model",
                            "created": 0,
                            "owned_by": "fake-hermes",
                        }
                    ],
                }
            )
            return
        if path.startswith("/api/sessions/") and path.endswith("/messages"):
            self._record({"kind": "session-messages"})
            self._send_json({"messages": []})
            return
        if path.startswith("/api/sessions/"):
            self._record({"kind": "session-get"})
            self._send_json({"session": {"id": path.rsplit("/", 1)[-1]}})
            return
        if path in ("/", "/v1/models"):
            self._record({"kind": "root"})
            self._send_json({"status": "ok", "models": ["hermes-agent"]})
            return
        self._record({"kind": "unhandled-get"})
        self._send_json({"error": "not implemented by the fake"}, status=404)

    def do_POST(self) -> None:  # noqa: N802
        path = urlparse(self.path).path
        raw = self._read_body()
        try:
            body = json.loads(raw) if raw else {}
        except json.JSONDecodeError:
            body = {"_raw": raw[:2000].decode("utf-8", "replace")}

        if path == "/api/sessions":
            self._record({"kind": "create-session", "body_keys": list(body)})
            self._send_json({"session": {"id": f"fake-session-{uuid.uuid4().hex[:8]}", "status": "idle"}})
            return

        if path.endswith("/chat/stream") or path == "/chat/stream":
            message = ""
            if isinstance(body, dict):
                message = str(body.get("message") or body.get("input") or "")
            STATE["turns"] = STATE["turns"] + 1
            self._record(
                {
                    "kind": "chat-stream",
                    "message": message,
                    "matches_expectation": (
                        STATE["expect_message"] is not None
                        and message == STATE["expect_message"]
                    ),
                }
            )
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "close")
            self.end_headers()

            reply = STATE["reply"]
            events = [
                ("run.started", {"run_id": "fake-run-1"}),
                ("assistant.delta", {"run_id": "fake-run-1", "delta": reply}),
                ("assistant.completed", {"run_id": "fake-run-1", "content": reply}),
            ]
            for name, data in events:
                self.wfile.write(f"event: {name}\ndata: {json.dumps(data)}\n\n".encode())
                self.wfile.flush()
                time.sleep(0.05)
            try:
                self.wfile.close()
            except OSError:
                pass
            return

        if path.startswith("/api/sessions/") and path.endswith("/continue"):
            self._record({"kind": "session-continue"})
            self._send_json({"session": {"id": "fake-session"}})
            return

        self._record({"kind": "unhandled-post", "body_keys": list(body) if isinstance(body, dict) else str(type(body))})
        self._send_json({"error": "not implemented by the fake"}, status=404)

    def do_DELETE(self) -> None:  # noqa: N802
        path = urlparse(self.path).path
        self._record({"kind": "delete"})
        self._send_json({}, status=200)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", default="", help="JSONL request log path")
    parser.add_argument("--expect-message", default=None,
                        help="reply and exit 0 only after a chat turn with this exact message")
    parser.add_argument("--reply", default="Fake Hermes reply.")
    parser.add_argument("--port", type=int, default=8642)
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--timeout", type=float, default=180.0,
                        help="exit 1 if no expected turn arrives within this many seconds")
    args = parser.parse_args()

    if args.log:
        Path(args.log).parent.mkdir(parents=True, exist_ok=True)
        # Start each run with an empty log so a stale file cannot pass the check.
        Path(args.log).write_text("", encoding="utf-8")

    STATE["log_path"] = args.log
    STATE["expect_message"] = args.expect_message
    STATE["reply"] = args.reply

    server = ThreadingHTTPServer((args.host, args.port), Handler)
    server.daemon_threads = True
    # serve_forever must run on its own thread: the main thread below waits
    # for the expected chat turn (or sleeps) and must still serve requests.
    threading.Thread(target=server.serve_forever, daemon=True).start()

    # With no expected turn the fake serves until it is killed (the harness
    # owns its lifetime); with an expectation it exits 0 as soon as that turn
    # arrives and 1 when the deadline passes.
    deadline = (
        time.time() + args.timeout if args.expect_message else float("inf")
    )
    print(
        json.dumps({"event": "listening", "host": args.host, "port": args.port}),
        flush=True,
    )

    while time.time() < deadline:
        if STATE["expect_message"] is None:
            # No expected message: serve until killed.
            time.sleep(0.5)
            continue
        # Read the log tail for the expected turn (the handler also records it).
        try:
            with open(STATE["log_path"], encoding="utf-8") as fh:
                for line in fh:
                    try:
                        row = json.loads(line)
                    except json.JSONDecodeError:
                        continue
                    if (
                        row.get("kind") == "chat-stream"
                        and row.get("message") == STATE["expect_message"]
                    ):
                        print(
                            json.dumps(
                                {
                                    "event": "expected-turn",
                                    "message": STATE["expect_message"],
                                }
                            ),
                            flush=True,
                        )
                        server.shutdown()
                        server.server_close()
                        sys.stdout.flush()
                        sys.stderr.flush()
                        os._exit(0)
        except FileNotFoundError:
            pass
        time.sleep(0.25)

    print(
        json.dumps({"event": "timeout", "expect_message": STATE["expect_message"]}),
        flush=True,
    )
    server.shutdown()
    server.server_close()
    sys.stdout.flush()
    sys.stderr.flush()
    os._exit(1)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except OSError as exc:
        print(json.dumps({"event": "bind-error", "error": str(exc)}), flush=True)
        raise SystemExit(2)