#!/usr/bin/env python3
"""Receive Dokploy custom-webhook notifications and post them to Slack.

Dokploy posts JSON to {endpoint} with a body shaped like:
  {"title": "Build Success", "message": "...", "projectName": "...",
   "applicationName": "...", "applicationType": "...", "buildLink": "...",
   "timestamp": "...", "date": "...", "domains": "...", "status": "...",
   "type": "build"}

We accept only POSTs whose path carries the shared secret, then relay the
event to Slack with chat.postMessage. Everything is logged to stdout
(journald); a failed Slack call is logged but still answers 200 so Dokploy
does not treat the delivery as a build failure.
"""
import json
import os
import sys
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

SECRET = os.environ.get("HOOK_SECRET", "")
SLACK_TOKEN = os.environ.get("SLACK_BOT_TOKEN", "")
CHANNEL = os.environ.get("SLACK_CHANNEL", "")
BIND = os.environ.get("BIND_ADDR", "0.0.0.0")
PORT = int(os.environ.get("BIND_PORT", "9780"))

ICONS = {
    "success": ":white_check_mark:",
    "error": ":x:",
    "failure": ":x:",
    "failed": ":x:",
}


def log(msg):
    print(msg, flush=True)


def format_message(payload):
    title = str(payload.get("title") or "Dokploy event")
    status = str(payload.get("status") or "").lower()
    icon = ICONS.get(status, ":large_blue_circle:")
    lines = [f"{icon} *{title}*"]

    message = str(payload.get("message") or "").strip()
    if message:
        lines.append(message)

    project = str(payload.get("projectName") or "").strip()
    app = str(payload.get("applicationName") or "").strip()
    kind = str(payload.get("applicationType") or payload.get("type") or "").strip()
    target = " / ".join(part for part in (project, app) if part)
    if target:
        lines.append(f"`{target}`" + (f"  ({kind})" if kind else ""))

    domains = str(payload.get("domains") or "").strip()
    if domains:
        lines.append(f"domains: {domains}")

    link = str(payload.get("buildLink") or payload.get("link") or "").strip()
    if link:
        lines.append(link)

    when = str(payload.get("date") or payload.get("timestamp") or "").strip()
    if when:
        lines.append(f"_{when}_")

    return "\n".join(lines)


def post_to_slack(text):
    if not SLACK_TOKEN or not CHANNEL:
        log("slack: missing SLACK_BOT_TOKEN or SLACK_CHANNEL")
        return False
    body = json.dumps({"channel": CHANNEL, "text": text, "unfurl_links": False}).encode()
    req = urllib.request.Request(
        "https://slack.com/api/chat.postMessage",
        data=body,
        headers={
            "Content-Type": "application/json; charset=utf-8",
            "Authorization": f"Bearer {SLACK_TOKEN}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=15) as resp:
            data = json.loads(resp.read().decode())
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        log(f"slack: request failed: {exc}")
        return False
    if not data.get("ok"):
        log(f"slack: rejected: {data.get('error')}")
        return False
    log(f"slack: posted ts={data.get('ts')} channel={data.get('channel')}")
    return True


class Handler(BaseHTTPRequestHandler):
    server_version = "dokploy-notify/1"

    def _answer(self, code, body=b""):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self._answer(200, b'{"ok":true}')
        else:
            self._answer(404, b'{"error":"not found"}')

    def do_POST(self):
        expected = f"/hook/{SECRET}" if SECRET else "/hook"
        if not self.path.startswith(expected):
            log(f"reject: bad path {self.path!r}")
            self._answer(404, b'{"error":"not found"}')
            return
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length else b""
        try:
            payload = json.loads(raw.decode() or "{}")
        except (UnicodeDecodeError, json.JSONDecodeError):
            payload = {"title": "Dokploy event", "message": raw.decode(errors="replace")[:1500]}
        log("payload: " + json.dumps(payload)[:1000])
        post_to_slack(format_message(payload))
        self._answer(200, b'{"ok":true}')

    def log_message(self, fmt, *args):
        log("http: " + (fmt % args))


def main():
    if not SECRET:
        log("fatal: HOOK_SECRET is empty; refusing to start")
        sys.exit(1)
    log(f"listening on {BIND}:{PORT}, channel={CHANNEL or '(unset)'}")
    ThreadingHTTPServer((BIND, PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
