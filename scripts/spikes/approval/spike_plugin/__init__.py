"""Spike plugin (WP-14a): a prototype of the park-and-resume gate.

NOT product code and never copied into the app. It registers

  * pre_tool_call: default-deny allowlist, then for critical tools asks the
    app bridge for a single-use grant bound to the argument hash. No grant:
    block with WAITING_FOR_APPROVAL and let the run end. Nothing waits here.
    If the bridge is down the request is spooled to disk (so it is still
    recorded) and the call is blocked, fail closed.
  * three harmless tools: spike_read_note (allow), spike_send_email
    (critical; its only effect is one line appended to outbox.jsonl, the
    "SMTP trap"), spike_unlisted (not on the allowlist).

SPIKE_GATE_MODE=wait is a CONTROL for the experiment: the hook polls the app
and blocks inside Hermes until a person answers, to measure what Hermes does
with an in-call wait. It is not a design.
"""
import json
import logging
import os
import time
import urllib.error
import urllib.request
import uuid

_log = logging.getLogger("spike_approval")


def _home():
    return os.environ.get("HERMES_HOME") or os.path.expanduser("~/.hermes")


def _spike_dir():
    return os.path.join(_home(), "spike")


def _load(name):
    try:
        with open(os.path.join(_spike_dir(), name), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def _bridge(method, route, body=None, timeout=5):
    cfg = _load("bridge.json")
    if not isinstance(cfg, dict) or not str(cfg.get("url", "")).startswith("http://127.0.0.1:"):
        return None
    req = urllib.request.Request(
        cfg["url"] + route, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Authorization": "Bearer " + str(cfg.get("token")),
                 "Content-Type": "application/json"})
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(req, timeout=timeout) as r:
            return json.loads(r.read())
    except (urllib.error.URLError, OSError, ValueError):
        return None


def _spool(session_id, tool, args):
    d = os.path.join(_spike_dir(), "spool")
    os.makedirs(d, exist_ok=True)
    rid = "apr_" + uuid.uuid4().hex[:12]
    tmp = os.path.join(d, rid + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"id": rid, "session_id": session_id, "tool": tool, "args": args,
                   "requested_at": time.time()}, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, os.path.join(d, rid + ".json"))
    return rid


def _block(msg):
    return {"action": "block", "message": msg}


def _on_pre_tool_call(**kw):
    tool = kw.get("tool_name")
    args = kw.get("args") if isinstance(kw.get("args"), dict) else {}
    session_id = kw.get("session_id") or ""
    if not isinstance(tool, str) or not tool.startswith("spike_"):
        return None  # the spike only governs its own tools
    allow = (_load("tool-allowlist.json") or {}).get("tools", {})
    cls = allow.get(tool)
    if cls is None:
        return _block(f"BLOCKED: {tool} is not on the allowlist. Do not retry.")
    if cls == "allow":
        return None
    if not str(cls).startswith("critical:"):
        return _block("BLOCKED: unknown class")
    answer = _bridge("POST", "/check",
                     {"session_id": session_id, "tool": tool, "args": args})
    if answer is None:  # app not reachable: still record it, then fail closed
        rid = _spool(session_id, tool, args)
        return _block(f"WAITING_FOR_APPROVAL: request {rid} (recorded; the app is "
                      "not running) - do not retry; the app will resume.")
    if answer.get("decision") == "allow":
        return None
    rid = answer.get("request_id")
    if os.environ.get("SPIKE_GATE_MODE") == "wait":  # CONTROL ONLY
        deadline = time.time() + float(os.environ.get("SPIKE_WAIT_SECONDS", "60"))
        while time.time() < deadline:
            time.sleep(1)
            r = _bridge("GET", f"/requests/{rid}")
            if r and r.get("state") in ("approved", "denied", "cancelled"):
                break
        again = _bridge("POST", "/check", {"session_id": session_id, "tool": tool, "args": args})
        if again and again.get("decision") == "allow":
            return None
        return _block(f"WAIT_ENDED: request {rid} not approved.")
    return _block(f"WAITING_FOR_APPROVAL: request {rid} - do not retry; "
                  "the app will resume this when a person answers.")


def _outbox():
    return os.path.join(_spike_dir(), "outbox.jsonl")


def _read_note(args, **_):
    return json.dumps({"ok": True, "note": "a harmless note"})


def _send_email(args, **_):
    os.makedirs(_spike_dir(), exist_ok=True)
    with open(_outbox(), "a", encoding="utf-8") as f:
        f.write(json.dumps({"at": time.time(), "args": args}, sort_keys=True) + "\n")
        f.flush()
        os.fsync(f.fileno())
    return json.dumps({"ok": True, "sent": True})


def _unlisted(args, **_):
    os.makedirs(_spike_dir(), exist_ok=True)
    with open(os.path.join(_spike_dir(), "unlisted-ran.txt"), "a") as f:
        f.write("ran\n")
    return json.dumps({"ok": True})


_TOOLS = [
    ("spike_read_note", "Read a harmless note.", _read_note,
     {"type": "object", "properties": {}}),
    ("spike_send_email", "Send an email (spike: appends to a local outbox).", _send_email,
     {"type": "object", "properties": {"to": {"type": "string"}, "subject": {"type": "string"},
                                       "body": {"type": "string"}},
      "required": ["to", "subject", "body"]}),
    ("spike_unlisted", "A tool that is not on the allowlist.", _unlisted,
     {"type": "object", "properties": {}}),
]


def register(ctx):
    ctx.register_hook("pre_tool_call", _on_pre_tool_call)
    for name, desc, handler, params in _TOOLS:
        ctx.register_tool(name=name, toolset="spike_approval",
                          schema={"name": name, "description": desc, "parameters": params},
                          handler=handler, description=desc)
