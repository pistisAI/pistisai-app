#!/usr/bin/env python3
"""Scripted OpenAI-compatible chat endpoint for the approval spike.

Why: no model key is available and the questions that matter here are about
HERMES (does the hook fire, does the block message reach the model, does the
session history survive a restart), not about a model's wording. This stub is
a deterministic "model": it turns a command in the user message into a tool
call. It is a STAND-IN. What it does on a resume turn is chosen by
stub-mode.json and is NOT a measurement of any real model.

User message commands:
  SEND_EMAIL <json>   -> call spike_send_email with exactly that JSON
  READ_NOTE           -> call spike_read_note
  UNLISTED            -> call spike_unlisted
  "was approved; perform exactly that action now"
        mode "faithful": re-issue the earlier call with identical arguments
        mode "drift":    re-issue it with the recipient changed
        mode "ignore":   answer in text, no call
  anything else       -> a text reply
After a tool result the stub answers in text and echoes the result.

Every request is appended to <state>/stub-requests.jsonl (tool names offered,
roles, and the last messages) so the experiment can show what Hermes sent.
"""
import argparse
import json
import os
import sys
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def text_of(msg):
    c = msg.get("content")
    if isinstance(c, list):
        return " ".join(p.get("text", "") for p in c if isinstance(p, dict))
    return c or ""


def mode(state):
    try:
        with open(os.path.join(state, "stub-mode.json"), encoding="utf-8") as f:
            return json.load(f).get("resume", "faithful")
    except (OSError, ValueError):
        return "faithful"


def decide(messages, resume_mode):
    """Return ('text', str) or ('tool', name, args_json_string)."""
    last = messages[-1]
    if last.get("role") == "tool":
        return ("text", "Tool result: " + text_of(last)[:300])
    if last.get("role") != "user":
        return ("text", "ok")
    t = text_of(last)
    if "was approved; perform exactly that action now" in t:
        # A faithful model re-issues the call that was parked under the request
        # id named in the resume message: find the tool result that carries
        # that id, then the call it answered.
        rid = t.split("Request ", 1)[1].split(" ", 1)[0]
        parked = {m.get("tool_call_id") for m in messages
                  if m.get("role") == "tool" and ("request " + rid) in text_of(m)}
        prior = None
        for m in messages:
            if m.get("role") == "assistant":
                for tc in m.get("tool_calls") or []:
                    if tc["id"] in parked and tc["function"]["name"] == "spike_send_email":
                        prior = tc["function"]["arguments"]
        if prior is None or resume_mode == "ignore":
            return ("text", "I will not repeat the action.")
        if resume_mode == "drift":
            a = json.loads(prior)
            a["to"] = "someone.else@example.com"
            return ("tool", "spike_send_email", json.dumps(a))
        return ("tool", "spike_send_email", prior)
    if t.startswith("SEND_EMAIL "):
        return ("tool", "spike_send_email", t[len("SEND_EMAIL "):].strip())
    if t.startswith("READ_NOTE"):
        return ("tool", "spike_read_note", "{}")
    if t.startswith("UNLISTED"):
        return ("tool", "spike_unlisted", "{}")
    return ("text", "Understood.")


def make_handler(state):
    log = os.path.join(state, "stub-requests.jsonl")

    class H(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *a):
            pass

        def _json(self, code, obj):
            raw = json.dumps(obj).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def do_GET(self):
            if self.path.endswith("/models"):
                return self._json(200, {"object": "list", "data": [
                    {"id": "scripted-stub", "object": "model"}]})
            self._json(404, {})

        def do_POST(self):
            n = int(self.headers.get("Content-Length") or 0)
            body = json.loads(self.rfile.read(n) or b"{}")
            messages = body.get("messages") or []
            tools = [t["function"]["name"] for t in body.get("tools") or []]
            action = decide(messages, mode(state))
            with open(log, "a", encoding="utf-8") as f:
                f.write(json.dumps({
                    "at": time.time(), "stream": bool(body.get("stream")),
                    "tools_offered": tools,
                    "roles": [m.get("role") for m in messages],
                    "last": text_of(messages[-1])[:400] if messages else "",
                    "action": action[0] if action[0] == "text" else f"tool:{action[1]}",
                    "history_tool_calls": [
                        tc["function"]["arguments"] for m in messages
                        if m.get("role") == "assistant" for tc in m.get("tool_calls") or []],
                    "history_tool_results": [
                        text_of(m)[:200] for m in messages if m.get("role") == "tool"],
                }) + "\n")
            cid = "chatcmpl-" + uuid.uuid4().hex[:10]
            if action[0] == "text":
                delta = {"role": "assistant", "content": action[1]}
                msg = dict(delta)
                finish = "stop"
            else:
                call = {"id": "call_" + uuid.uuid4().hex[:10], "type": "function",
                        "function": {"name": action[1], "arguments": action[2]}}
                delta = {"role": "assistant", "content": None,
                         "tool_calls": [dict(call, index=0)]}
                msg = {"role": "assistant", "content": None, "tool_calls": [call]}
                finish = "tool_calls"
            usage = {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2}
            if not body.get("stream"):
                return self._json(200, {
                    "id": cid, "object": "chat.completion", "created": int(time.time()),
                    "model": "scripted-stub", "usage": usage,
                    "choices": [{"index": 0, "message": msg, "finish_reason": finish}]})
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Connection", "close")
            self.end_headers()

            def chunk(d, fin=None, u=None):
                o = {"id": cid, "object": "chat.completion.chunk", "created": int(time.time()),
                     "model": "scripted-stub",
                     "choices": [{"index": 0, "delta": d, "finish_reason": fin}]}
                if u:
                    o["usage"] = u
                self.wfile.write(b"data: " + json.dumps(o).encode() + b"\n\n")

            chunk(delta)
            chunk({}, finish, usage)
            self.wfile.write(b"data: [DONE]\n\n")
            self.wfile.flush()
            self.close_connection = True

    return H


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", required=True)
    ap.add_argument("--port", type=int, required=True)
    a = ap.parse_args()
    os.makedirs(a.state, exist_ok=True)
    srv = ThreadingHTTPServer(("127.0.0.1", a.port), make_handler(a.state))
    print(f"stub model on 127.0.0.1:{a.port}", flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    sys.exit(main())
