#!/usr/bin/env python3
"""Spike stand-in for the app side of the approval gate (plan WP-14a).

NOT product code. A tiny loopback HTTP service over one SQLite file that
models what the app would own:

  * approval_requests: id, tool, args (exact JSON), args_hash, state
    (pending | approved | denied | cancelled), requested_at, decided_at,
    approver, device, reason, grant_consumed_at
  * a single-use grant, bound to the argument hash, created by an approval
  * NO timer anywhere: nothing here ever changes a pending request on its own.

"Denied" is only a person's refusal (state=denied). "Nobody answered" is
state=pending with decided_at NULL. The derived `outcome` field names them
differently: approved | denied | cancelled | unanswered.

Endpoints (Bearer token, loopback only):
  POST /check              {session_id, tool, args}  -> {decision, request_id}
  GET  /requests[?state=]  list (what every mirror would render)
  GET  /requests/<id>
  GET  /checks[?session=<id>]  every gate question asked, in order (fidelity record)
  POST /requests/<id>/decide  {decision: approve|deny, approver, device, reason}
  POST /requests/<id>/cancel  {approver, device}
  POST /ingest             replay the plugin's spool directory
"""
import argparse
import hashlib
import json
import os
import sqlite3
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

_LOCK = threading.Lock()

SCHEMA = """
CREATE TABLE IF NOT EXISTS approval_requests (
  id TEXT PRIMARY KEY, session_id TEXT, tool TEXT NOT NULL,
  args_json TEXT NOT NULL, args_hash TEXT NOT NULL,
  state TEXT NOT NULL DEFAULT 'pending',
  requested_at REAL NOT NULL, decided_at REAL,
  approver TEXT, device TEXT, reason TEXT,
  grant_consumed_at REAL, source TEXT NOT NULL DEFAULT 'bridge'
);
CREATE TABLE IF NOT EXISTS check_log (
  seq INTEGER PRIMARY KEY AUTOINCREMENT, at REAL NOT NULL, session_id TEXT,
  tool TEXT NOT NULL, args_hash TEXT NOT NULL, args_json TEXT NOT NULL,
  decision TEXT NOT NULL, request_id TEXT
);
"""


def args_hash(tool, args):
    canon = json.dumps({"tool": tool, "args": args}, sort_keys=True,
                       separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(canon.encode("utf-8")).hexdigest()


def outcome(row):
    if row["state"] == "pending":
        return "unanswered"
    return row["state"]


def to_dict(row):
    d = dict(row)
    d["outcome"] = outcome(row)
    d["args"] = json.loads(d.pop("args_json"))
    return d


class Store:
    def __init__(self, path, spool):
        self.path, self.spool = path, spool
        self.db = sqlite3.connect(path, check_same_thread=False, isolation_level=None)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("PRAGMA synchronous=FULL")
        self.db.executescript(SCHEMA)

    def _insert(self, session_id, tool, args, source, req_id=None, at=None):
        rid = req_id or "apr_" + uuid.uuid4().hex[:12]
        self.db.execute(
            "INSERT OR IGNORE INTO approval_requests (id, session_id, tool, args_json,"
            " args_hash, requested_at, source) VALUES (?,?,?,?,?,?,?)",
            (rid, session_id, tool, json.dumps(args, sort_keys=True),
             args_hash(tool, args), at or time.time(), source))
        return rid

    def _log_check(self, session_id, tool, args, h, answer):
        self.db.execute(
            "INSERT INTO check_log (at, session_id, tool, args_hash, args_json, decision,"
            " request_id) VALUES (?,?,?,?,?,?,?)",
            (time.time(), session_id, tool, h, json.dumps(args, sort_keys=True),
             answer["decision"], answer["request_id"]))

    def checks(self, session_id=None):
        """Every call the gate was asked about, in order (the model-fidelity record)."""
        q, a = "SELECT * FROM check_log", ()
        if session_id:
            q, a = q + " WHERE session_id=?", (session_id,)
        out = []
        for r in self.db.execute(q + " ORDER BY seq", a):
            d = dict(r)
            d["args"] = json.loads(d.pop("args_json"))
            out.append(d)
        return out

    def check(self, session_id, tool, args):
        h = args_hash(tool, args)
        with _LOCK:
            self.db.execute("BEGIN IMMEDIATE")
            try:
                row = self.db.execute(
                    "SELECT id FROM approval_requests WHERE args_hash=? AND state='approved'"
                    " AND grant_consumed_at IS NULL ORDER BY decided_at LIMIT 1", (h,)).fetchone()
                if row:  # single use: consume atomically with the allow answer
                    self.db.execute("UPDATE approval_requests SET grant_consumed_at=? WHERE id=?",
                                    (time.time(), row["id"]))
                    answer = {"decision": "allow", "request_id": row["id"]}
                    self._log_check(session_id, tool, args, h, answer)
                    self.db.execute("COMMIT")
                    return answer
                row = self.db.execute(
                    "SELECT id FROM approval_requests WHERE args_hash=? AND state='pending'"
                    " AND session_id=?", (h, session_id)).fetchone()
                rid = row["id"] if row else self._insert(session_id, tool, args, "bridge")
                answer = {"decision": "park", "request_id": rid}
                self._log_check(session_id, tool, args, h, answer)
                self.db.execute("COMMIT")
                return answer
            except Exception:
                self.db.execute("ROLLBACK")
                raise

    def ingest_spool(self):
        """Pick up requests the plugin wrote while the app was not running."""
        n = 0
        if not os.path.isdir(self.spool):
            return 0
        for name in sorted(os.listdir(self.spool)):
            if not name.endswith(".json"):
                continue
            p = os.path.join(self.spool, name)
            try:
                with open(p, encoding="utf-8") as f:
                    r = json.load(f)
                with _LOCK:
                    self._insert(r["session_id"], r["tool"], r["args"], "spool",
                                 req_id=r["id"], at=r.get("requested_at"))
                os.remove(p)  # only after the row is committed (autocommit mode)
                n += 1
            except (OSError, ValueError, KeyError):
                continue
        return n

    def list(self, state=None):
        q = "SELECT * FROM approval_requests"
        a = ()
        if state:
            q += " WHERE state=?"
            a = (state,)
        return [to_dict(r) for r in self.db.execute(q + " ORDER BY requested_at", a)]

    def get(self, rid):
        r = self.db.execute("SELECT * FROM approval_requests WHERE id=?", (rid,)).fetchone()
        return to_dict(r) if r else None

    def decide(self, rid, state, approver, device, reason):
        with _LOCK:
            cur = self.db.execute(
                "UPDATE approval_requests SET state=?, decided_at=?, approver=?, device=?,"
                " reason=? WHERE id=? AND state='pending'",
                (state, time.time(), approver, device, reason, rid))
            return cur.rowcount == 1


def make_handler(store, token):
    class H(BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def _send(self, code, obj):
            raw = json.dumps(obj).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _authed(self):
            if self.headers.get("Authorization") != f"Bearer {token}":
                self._send(401, {"error": "unauthorized"})
                return False
            return True

        def _body(self):
            n = int(self.headers.get("Content-Length") or 0)
            return json.loads(self.rfile.read(n) or b"{}")

        def do_GET(self):
            if not self._authed():
                return
            path, _, qs = self.path.partition("?")
            if path == "/requests":
                state = qs.split("=", 1)[1] if qs.startswith("state=") else None
                return self._send(200, {"requests": store.list(state)})
            if path == "/checks":
                sid = qs.split("=", 1)[1] if qs.startswith("session=") else None
                return self._send(200, {"checks": store.checks(sid)})
            if path.startswith("/requests/"):
                r = store.get(path.rsplit("/", 1)[1])
                return self._send(200 if r else 404, r or {"error": "not_found"})
            self._send(404, {"error": "not_found"})

        def do_POST(self):
            if not self._authed():
                return
            body = self._body()
            parts = self.path.strip("/").split("/")
            if self.path == "/check":
                store.ingest_spool()
                return self._send(200, store.check(
                    body.get("session_id") or "", body["tool"], body.get("args") or {}))
            if self.path == "/ingest":
                return self._send(200, {"ingested": store.ingest_spool()})
            if len(parts) == 3 and parts[0] == "requests" and parts[2] in ("decide", "cancel"):
                if parts[2] == "decide":
                    d = body.get("decision")
                    if d not in ("approve", "deny"):
                        return self._send(400, {"error": "bad_decision"})
                    state = "approved" if d == "approve" else "denied"
                else:
                    state = "cancelled"
                ok = store.decide(parts[1], state, body.get("approver"), body.get("device"),
                                  body.get("reason"))
                return self._send(200 if ok else 409, {"ok": ok, "state": state if ok else None})
            self._send(404, {"error": "not_found"})

    return H


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--spool", required=True)
    ap.add_argument("--hermes-home", required=True,
                    help="where to write <home>/spike/bridge.json for the plugin")
    ap.add_argument("--port", type=int, default=0)
    ap.add_argument("--token", default=None)
    a = ap.parse_args()
    token = a.token or uuid.uuid4().hex + uuid.uuid4().hex
    store = Store(a.db, a.spool)
    store.ingest_spool()
    srv = ThreadingHTTPServer(("127.0.0.1", a.port), make_handler(store, token))
    port = srv.server_address[1]
    d = os.path.join(a.hermes_home, "spike")
    os.makedirs(d, exist_ok=True)
    tmp = os.path.join(d, "bridge.json.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump({"version": 1, "url": f"http://127.0.0.1:{port}", "token": token}, f)
    os.replace(tmp, os.path.join(d, "bridge.json"))
    print(f"approval_app listening on 127.0.0.1:{port}", flush=True)
    srv.serve_forever()


if __name__ == "__main__":
    main()
