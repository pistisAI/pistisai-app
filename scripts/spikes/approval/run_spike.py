#!/usr/bin/env python3
"""Park-and-resume spike driver (plan WP-14a, issue #1351).

Runs the experiment against the REAL pinned Hermes (installed by
scripts/hermes/install-hermes.sh) with no model key: a scripted stub stands
in for the model (stub_model.py), a prototype plugin gate (spike_plugin/)
parks critical calls, and a tiny stand-in for the app (approval_app.py) owns
the durable records. Everything between the stub and the gate is real Hermes:
its API server, agent loop, plugin loader, pre_tool_call dispatch, tool
registry, session database and tool-result history.

Usage: run_spike.py --venv DIR [--out DIR] [--idle-seconds N] [--controls]
Exit 0 only when every check passed. Evidence: <out>/evidence.json and logs.
"""
import argparse
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
PRODUCT_PLUGIN = os.path.join(ROOT, "assets", "pistisai", "hermes", "plugins", "pistisai")
MANIFEST = os.path.join(ROOT, "assets", "pistisai", "hermes", "supported-hermes.json")

CHECKS = []
EVIDENCE = {"checks": [], "measurements": {}}


def check(name, ok, detail=""):
    CHECKS.append(bool(ok))
    EVIDENCE["checks"].append({"name": name, "ok": bool(ok), "detail": detail})
    print(("PASS " if ok else "FAIL ") + name + (f"  [{detail}]" if detail else ""), flush=True)


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def http(method, url, body=None, headers=None, timeout=60):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Content-Type": "application/json", **(headers or {})})
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    try:
        with opener.open(req, timeout=timeout) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except ValueError:
            return e.code, {"raw": raw.decode(errors="replace")}


class Rig:
    def __init__(self, venv, out, llm=None):
        # llm: None = the scripted stub model (the park/resume spike);
        # a dict {base_url, model, context_length, max_turns, toolsets} = a real
        # OpenAI-compatible endpoint (the model-fidelity mode, fidelity.py).
        self.llm = llm
        self.model_name = llm["model"] if llm else "scripted-stub"
        self.venv = os.path.abspath(venv)
        self.out = os.path.abspath(out)
        self.home = os.path.join(self.out, "hermes-home")
        self.spike = os.path.join(self.home, "spike")
        self.db = os.path.join(self.out, "approvals.sqlite")
        self.stub_port = free_port()
        self.hermes_port = free_port()
        self.key = "psk_" + os.urandom(24).hex()
        self.procs = {}
        with open(MANIFEST) as f:
            self.pinned = json.load(f)["version"]

    # -- setup ---------------------------------------------------------
    def setup(self):
        shutil.rmtree(self.out, ignore_errors=True)
        os.makedirs(os.path.join(self.home, "plugins"))
        os.makedirs(self.spike)
        shutil.copytree(PRODUCT_PLUGIN, os.path.join(self.home, "plugins", "pistisai"))
        shutil.copytree(os.path.join(HERE, "spike_plugin"),
                        os.path.join(self.home, "plugins", "spike_approval"),
                        ignore=shutil.ignore_patterns("__pycache__"))
        cfg = {"model": {"default": "scripted-stub", "provider": "custom",
                         "base_url": f"http://127.0.0.1:{self.stub_port}/v1",
                         "api_key": "not-a-real-key"}}
        if self.llm:
            cfg["model"] = {"default": self.llm["model"], "provider": "custom",
                            "base_url": self.llm["base_url"], "api_key": "not-a-real-key",
                            "context_length": self.llm["context_length"]}
            cfg["agent"] = {"max_turns": self.llm["max_turns"]}
            if self.llm.get("toolsets"):
                cfg["platform_toolsets"] = {"api_server": list(self.llm["toolsets"])}
        with open(os.path.join(self.home, "config.yaml"), "w") as f:
            json.dump(cfg, f)  # JSON is valid YAML
        # Plugins are enabled AFTER the model config is written: `hermes plugins
        # enable` edits config.yaml in place and must keep the model block.
        for name in ("pistisai", "spike_approval"):
            r = subprocess.run([self.hermes(), "plugins", "enable", name, "--no-allow-tool-override"],
                               stdin=subprocess.DEVNULL,
                               env=self.env(), capture_output=True, text=True)
            check(f"plugin {name} enabled", r.returncode == 0, r.stdout.strip()[:80] + r.stderr.strip()[:80])
        with open(os.path.join(self.home, "config.yaml")) as f:
            text = f.read()
        check("model route survives plugin enable", self.model_name in text)
        self.write_allowlist()
        self.set_mode("faithful")

    def hermes(self):
        return os.path.join(self.venv, "bin", "hermes")

    def env(self, **extra):
        e = {k: v for k, v in os.environ.items()
             if not k.startswith(("HTTP_PROXY", "HTTPS_PROXY", "http_proxy", "https_proxy"))}
        e.update({"HERMES_HOME": self.home, "NO_PROXY": "127.0.0.1,localhost", **extra})
        return e

    def write_allowlist(self):
        with open(os.path.join(self.spike, "tool-allowlist.json"), "w") as f:
            json.dump({"version": 1, "tools": {
                "spike_read_note": "allow",
                "spike_send_email": "critical:sendEmail"}}, f)  # spike_unlisted: absent

    def set_mode(self, resume):
        with open(os.path.join(self.out, "stub-mode.json"), "w") as f:
            json.dump({"resume": resume}, f)

    # -- processes -----------------------------------------------------
    def spawn(self, name, argv, env=None, log=None):
        lf = open(os.path.join(self.out, log or f"{name}.log"), "ab")
        p = subprocess.Popen(argv, env=env or self.env(), stdout=lf, stderr=subprocess.STDOUT,
                             start_new_session=True)
        self.procs[name] = p
        return p

    def kill9(self, name):
        p = self.procs.pop(name, None)
        if p and p.poll() is None:
            os.killpg(p.pid, signal.SIGKILL)
            p.wait()
        return p is not None

    def start_stub(self):
        self.spawn("stub", [sys.executable, os.path.join(HERE, "stub_model.py"),
                            "--state", self.out, "--port", str(self.stub_port)])
        self.wait_port(self.stub_port)

    def start_app(self, tag):
        self.spawn(f"app-{tag}", [sys.executable, os.path.join(HERE, "approval_app.py"),
                                  "--db", self.db, "--spool", os.path.join(self.spike, "spool"),
                                  "--hermes-home", self.home], log=f"app-{tag}.log")
        for _ in range(100):
            try:
                self.app_cfg()
                if self.app("GET", "/requests") is not None:
                    return
            except Exception:
                pass
            time.sleep(0.1)
        raise RuntimeError("approval app did not start")

    def start_hermes(self, tag, **env):
        self.spawn(f"hermes-{tag}", [self.hermes(), "gateway", "run"],
                   env=self.env(API_SERVER_ENABLED="true", API_SERVER_KEY=self.key,
                                API_SERVER_HOST="127.0.0.1", API_SERVER_PORT=str(self.hermes_port),
                                **env), log=f"hermes-{tag}.log")
        for _ in range(120):
            try:
                st, body = http("GET", self.hurl("/health"), timeout=2)
                if st == 200:
                    return body
            except Exception:
                pass
            time.sleep(1)
        raise RuntimeError("Hermes did not become healthy; see " + self.out)

    def wait_port(self, port):
        for _ in range(100):
            with socket.socket() as s:
                if s.connect_ex(("127.0.0.1", port)) == 0:
                    return
            time.sleep(0.1)
        raise RuntimeError(f"port {port} never opened")

    def stop_all(self):
        for name in list(self.procs):
            self.kill9(name)

    # -- clients -------------------------------------------------------
    def hurl(self, path):
        return f"http://127.0.0.1:{self.hermes_port}{path}"

    def hh(self):
        return {"Authorization": f"Bearer {self.key}"}

    def app_cfg(self):
        with open(os.path.join(self.spike, "bridge.json")) as f:
            return json.load(f)

    def app(self, method, route, body=None):
        c = self.app_cfg()
        st, out = http(method, c["url"] + route, body, {"Authorization": "Bearer " + c["token"]}, 10)
        return out

    def create_session(self, sid):
        st, body = http("POST", self.hurl("/api/sessions"), {"id": sid}, self.hh())
        assert st in (200, 201), (st, body)

    def chat(self, sid, message, timeout=120):
        t0 = time.time()
        st, body = http("POST", self.hurl(f"/api/sessions/{sid}/chat"), {"message": message},
                        self.hh(), timeout)
        return st, body, time.time() - t0

    def messages(self, sid):
        st, body = http("GET", self.hurl(f"/api/sessions/{sid}/messages"), headers=self.hh())
        return body.get("data") or []

    def outbox(self):
        p = os.path.join(self.spike, "outbox.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f if x.strip()]

    def stub_log(self):
        p = os.path.join(self.out, "stub-requests.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f if x.strip()]

    def pending(self):
        return self.app("GET", "/requests?state=pending")["requests"]


def find_tool_result(msgs, needle):
    return any(isinstance(m, dict) and m.get("role") == "tool" and needle in json.dumps(m)
               for m in (msgs if isinstance(msgs, list) else []))


def run(args):
    rig = Rig(args.venv, args.out)
    try:
        return scenario(rig, args)
    finally:
        rig.stop_all()
        with open(os.path.join(rig.out, "evidence.json"), "w") as f:
            json.dump(EVIDENCE, f, indent=2)


def scenario(rig, args):
    mail = {"to": "payee@example.com", "subject": "Invoice 42", "body": "Please find it attached. ünïcode ✓"}

    rig.setup()
    rig.start_stub()
    rig.start_app("a1")
    health = rig.start_hermes("h1")
    check("runtime is the pinned Hermes", health.get("version") == rig.pinned,
          f"running {health.get('version')} pinned {rig.pinned}")
    rig.create_session("spike-s1")

    # ---- (1) interception -------------------------------------------------
    st, _, _ = rig.chat("spike-s1", "UNLISTED")
    check("1a unknown tool is blocked by default deny (side effect absent)",
          st == 200 and not os.path.exists(os.path.join(rig.spike, "unlisted-ran.txt")),
          f"http {st}")
    rig.chat("spike-s1", "READ_NOTE")
    msgs = rig.messages("spike-s1")
    check("1b allowed read tool runs through the same hook", find_tool_result(msgs, "harmless note"))
    offered = {t for r in rig.stub_log() for t in r["tools_offered"]}
    check("1c the plugin tools are offered to the model by real Hermes",
          {"spike_send_email", "spike_read_note"} <= offered, ",".join(sorted(t for t in offered if t.startswith("spike")))[:100])

    # ---- (2) park ---------------------------------------------------------
    st, _, dt = rig.chat("spike-s1", "SEND_EMAIL " + json.dumps(mail))
    EVIDENCE["measurements"]["park_turn_seconds"] = round(dt, 2)
    msgs = rig.messages("spike-s1")
    check("2a critical call is intercepted: tool did not run, run ended normally",
          st == 200 and rig.outbox() == [] and find_tool_result(msgs, "WAITING_FOR_APPROVAL"),
          f"http {st}, turn {dt:.2f}s")
    p = rig.pending()
    check("2b a pending request exists with the exact original arguments",
          len(p) == 1 and p[0]["args"] == mail and p[0]["outcome"] == "unanswered", json.dumps(p[0]["args"])[:60] if p else "none")
    r1 = p[0]["id"] if p else None
    before = json.dumps(p, sort_keys=True)

    # ---- (2) kill Hermes AND the app, restart both ---------------------------
    rig.kill9("hermes-h1")
    rig.kill9("app-a1")
    if args.idle_seconds:
        print(f"... idle {args.idle_seconds}s with Hermes and the app both dead", flush=True)
        time.sleep(args.idle_seconds)
    rig.start_app("a2")  # a second instance on the same durable store
    after = json.dumps(rig.pending(), sort_keys=True)
    check("2c pending request survives SIGKILL of Hermes and the app (row identical)",
          before == after and r1 is not None)
    rig.start_hermes("h2")
    check("2d session history survives the Hermes restart (parked call + block message)",
          find_tool_result(rig.messages("spike-s1"), "WAITING_FOR_APPROVAL"))

    # ---- (3) approve on the second instance, resume -----------------------
    # Resume without approval first: nothing may run.
    ok = rig.app("POST", f"/requests/{r1}/decide",
                 {"decision": "approve", "approver": "owner", "device": "mirror-phone"})
    check("3a approval recorded with approver and device", ok.get("ok") is True)
    row = rig.app("GET", f"/requests/{r1}")
    check("3b row shows approved, approver, device, decided_at",
          row["state"] == "approved" and row["approver"] == "owner" and row["device"] == "mirror-phone"
          and row["decided_at"], row["outcome"])
    check("3c approving alone does not run the action", rig.outbox() == [])
    n_before = len(rig.stub_log())
    rig.chat("spike-s1", f"Request {r1} was approved; perform exactly that action now")
    box = rig.outbox()
    check("3d resumed turn: action ran exactly once with the exact original arguments",
          len(box) == 1 and box[0]["args"] == mail, f"{len(box)} send(s)")
    resumed = rig.stub_log()[n_before:]
    seen = [json.loads(a) for r in resumed for a in r["history_tool_calls"]]
    check("3e Hermes put the parked call and the block text in the model's history on resume",
          mail in seen and any("WAITING_FOR_APPROVAL" in x for r in resumed for x in r["history_tool_results"]))
    row = rig.app("GET", f"/requests/{r1}")
    check("3f grant consumed exactly once", row["grant_consumed_at"] is not None)

    # ---- single use ------------------------------------------------------
    rig.chat("spike-s1", f"Request {r1} was approved; perform exactly that action now")
    check("3g replaying the resume does not send again (single-use grant)", len(rig.outbox()) == 1)
    check("3h ... it parked a NEW request instead", len(rig.pending()) == 1 and rig.pending()[0]["id"] != r1)
    r_replay = rig.pending()[0]["id"]
    rig.app("POST", f"/requests/{r_replay}/cancel", {"approver": "owner", "device": "hub"})

    # ---- changed arguments re-park -----------------------------------------
    mail2 = dict(mail, subject="Invoice 43")
    rig.chat("spike-s1", "SEND_EMAIL " + json.dumps(mail2))
    r2 = rig.pending()[0]["id"]
    rig.app("POST", f"/requests/{r2}/decide", {"decision": "approve", "approver": "owner", "device": "hub"})
    rig.set_mode("drift")
    rig.chat("spike-s1", f"Request {r2} was approved; perform exactly that action now")
    p = rig.pending()
    check("4a drifted arguments do not run (fail closed)", len(rig.outbox()) == 1)
    check("4b drifted call parked as a new request with the drifted arguments",
          len(p) == 1 and p[0]["args"]["to"] == "someone.else@example.com", p[0]["id"] if p else "")
    check("4c the original grant is still unconsumed",
          rig.app("GET", f"/requests/{r2}")["grant_consumed_at"] is None)
    rig.app("POST", f"/requests/{p[0]['id']}/cancel", {"approver": "owner", "device": "hub"})
    rig.set_mode("faithful")
    rig.chat("spike-s1", f"Request {r2} was approved; perform exactly that action now")
    check("4d faithful retry with the approved arguments then runs once", len(rig.outbox()) == 2
          and rig.outbox()[1]["args"] == mail2)

    # ---- (4) denied vs unanswered vs cancelled ------------------------------
    mail3 = dict(mail, subject="Invoice 44")
    rig.chat("spike-s1", "SEND_EMAIL " + json.dumps(mail3))
    r3 = rig.pending()[0]["id"]
    rig.app("POST", f"/requests/{r3}/decide",
            {"decision": "deny", "approver": "owner", "device": "mirror-phone", "reason": "not this one"})
    mail4 = dict(mail, subject="Invoice 45")
    rig.chat("spike-s1", "SEND_EMAIL " + json.dumps(mail4))
    r4 = rig.pending()[0]["id"]
    mail5 = dict(mail, subject="Invoice 46")
    rig.chat("spike-s1", "SEND_EMAIL " + json.dumps(mail5))
    r5 = [x for x in rig.pending() if x["id"] != r4][0]["id"]
    rig.app("POST", f"/requests/{r5}/cancel", {"approver": "owner", "device": "hub"})
    rows = {k: rig.app("GET", f"/requests/{v}") for k, v in (("denied", r3), ("unanswered", r4), ("cancelled", r5))}
    check("5a denied is recorded as denied with approver, device, reason",
          rows["denied"]["outcome"] == "denied" and rows["denied"]["reason"] == "not this one"
          and rows["denied"]["approver"] == "owner")
    check("5b nobody answered is recorded as pending/unanswered with no decider and no decision time",
          rows["unanswered"]["outcome"] == "unanswered" and rows["unanswered"]["decided_at"] is None
          and rows["unanswered"]["approver"] is None)
    check("5c cancelled is a third, different outcome", rows["cancelled"]["outcome"] == "cancelled")
    check("5d the three outcomes are pairwise distinct",
          len({r["outcome"] for r in rows.values()}) == 3)
    rig.chat("spike-s1", f"Request {r3} was approved; perform exactly that action now")  # deny cannot be resumed
    rig.chat("spike-s1", f"Request {r5} was approved; perform exactly that action now")
    boxed = [b["args"]["subject"] for b in rig.outbox()]
    check("5e denied and cancelled requests leave no side effect, even if the model tries",
          "Invoice 44" not in boxed and "Invoice 46" not in boxed, ",".join(boxed))
    check("5f the unanswered request is still pending", rig.app("GET", f"/requests/{r4}")["state"] == "pending")

    # ---- app down when the call is made ---------------------------------------
    rig.kill9("app-a2")
    mail6 = dict(mail, subject="Invoice 47")
    st, _, _ = rig.chat("spike-s1", "SEND_EMAIL " + json.dumps(mail6))
    spooled = [f for f in os.listdir(os.path.join(rig.spike, "spool")) if f.endswith(".json")] \
        if os.path.isdir(os.path.join(rig.spike, "spool")) else []
    check("6a app down: call is blocked (fail closed) and recorded in the spool",
          st == 200 and len(rig.outbox()) == 2 and len(spooled) == 1, f"spool={len(spooled)}")
    rig.start_app("a3")
    ids = {r["id"] for r in rig.pending()}
    check("6b spooled request becomes a pending record when the app returns",
          any(r["args"] == mail6 and r["source"] == "spool" for r in rig.app("GET", "/requests?state=pending")["requests"]),
          f"{len(ids)} pending")
    check("6c the still-unanswered request survived a third process generation", r4 in ids)

    # ---- (3b) in-hook wait control ------------------------------------------------
    if args.controls:
        controls(rig, mail, args.control_seconds)

    return 0 if all(CHECKS) else 1


def controls(rig, mail, secs):
    """Control: what Hermes does when the HOOK waits for the person."""
    rig.kill9("hermes-h2")
    rig.start_hermes("h3", SPIKE_GATE_MODE="wait", SPIKE_WAIT_SECONDS=str(secs))
    rig.create_session("spike-s2")
    m = dict(mail, subject="Control wait")
    import threading
    res = {}

    def turn():
        res["r"] = rig.chat("spike-s2", "SEND_EMAIL " + json.dumps(m), timeout=secs + 90)

    t = threading.Thread(target=turn)
    t0 = time.time()
    t.start()
    time.sleep(3)
    rid = [r for r in rig.pending() if r["args"] == m][0]["id"]
    time.sleep(secs + 5 - 3)  # nobody answers inside the window
    t.join()
    st, _, dt = res["r"]
    EVIDENCE["measurements"]["in_hook_wait_seconds"] = round(dt, 1)
    check(f"C1 in-hook wait of {secs}s (past the 30 s hook bound the runtime contract documents): Hermes lets it run to the end",
          st == 200 and dt >= secs - 1, f"turn took {dt:.1f}s, http {st}")
    check("C2 ... and when nobody answered inside it, the call did not run", len(rig.outbox()) == 2)
    check("C3 ... and the request is still pending afterwards (waiting ended, record did not)",
          rig.app("GET", f"/requests/{rid}")["state"] == "pending")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--venv", required=True)
    ap.add_argument("--out", default=os.path.join(os.environ.get("TMPDIR", "/tmp"), "approval-spike-out"))
    ap.add_argument("--idle-seconds", type=int, default=0,
                    help="keep Hermes and the app dead this long between kill and restart")
    ap.add_argument("--control-seconds", type=int, default=40,
                    help="length of the in-hook wait in the control (default 40; 330 crosses 300 s)")
    ap.add_argument("--controls", action="store_true",
                    help="also run the in-hook wait control (adds about 45 s)")
    a = ap.parse_args()
    rc = run(a)
    print(f"\n{sum(CHECKS)}/{len(CHECKS)} checks passed; evidence in {a.out}/evidence.json")
    return rc


if __name__ == "__main__":
    sys.exit(main())
