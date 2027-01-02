"""Desktop control bridge tools: loopback calls with the bridge token (#1289)."""

from __future__ import annotations

import http.server
import importlib.util
import json
import os
import sys
import tempfile
import threading
import unittest
import unittest.mock
from pathlib import Path

TOKEN = "t" * 12 + "-bridge-token-for-tests-0123456789"


def _load_plugin():
    root = Path(__file__).resolve().parents[2]
    path = root / "assets" / "pistisai" / "hermes" / "plugins" / "pistisai" / "__init__.py"
    spec = importlib.util.spec_from_file_location("pistisai_plugin_desktop_bridge", path)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules["pistisai_plugin_desktop_bridge"] = mod
    spec.loader.exec_module(mod)
    return mod


class _Handler(http.server.BaseHTTPRequestHandler):
    """Records requests; answers from ``server.responses`` by route."""

    def log_message(self, *_args):
        pass

    def _serve(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length).decode("utf-8") if length else ""
        self.server.requests.append({
            "method": self.command,
            "path": self.path,
            "headers": {k.lower(): v for k, v in self.headers.items()},
            "body": body,
        })
        status, payload, extra = self.server.responses.get(
            self.path, (200, {"ok": True}, {}))
        data = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for k, v in extra.items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    do_GET = _serve
    do_POST = _serve


class _Ctx:
    def __init__(self, with_tools=True, reject_check_fn=False, fail_on=None):
        self.hooks = {}
        self.tools = {}
        self.with_tools = with_tools
        self.reject_check_fn = reject_check_fn
        self.fail_on = fail_on
        if with_tools:
            self.register_tool = self._register_tool

    def register_hook(self, name, fn):
        self.hooks[name] = fn

    def register_platform_handler(self, *_args, **_kwargs):
        pass

    def _register_tool(self, name, toolset, schema, handler, check_fn=None,
                       description="", **_kw):
        if check_fn is not None and self.reject_check_fn:
            raise TypeError("check_fn not supported")
        if self.fail_on == name:
            raise RuntimeError("refused")
        self.tools[name] = {"toolset": toolset, "schema": schema,
                            "handler": handler, "check_fn": check_fn}


class DesktopBridgeTest(unittest.TestCase):
    def setUp(self):
        self.mod = _load_plugin()
        self.home = tempfile.TemporaryDirectory()
        self.addCleanup(self.home.cleanup)
        env = unittest.mock.patch.dict(os.environ, {"HERMES_HOME": self.home.name})
        env.start()
        self.addCleanup(env.stop)
        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
        self.server.requests = []
        self.server.responses = {}
        thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(thread.join, 5)
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.port = self.server.server_address[1]

    def _write_bridge(self, **overrides):
        data = {"version": 1, "url": f"http://127.0.0.1:{self.port}", "token": TOKEN}
        data.update(overrides)
        path = Path(self.home.name) / "pistisai" / "desktop-bridge.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data))
        return path

    # -- registration -------------------------------------------------------

    def test_registers_the_three_tools(self):
        ctx = _Ctx()
        self.mod.register(ctx)
        self.assertEqual(
            sorted(ctx.tools),
            ["pistisai_desktop_act", "pistisai_desktop_capabilities",
             "pistisai_desktop_read"])
        for name, tool in ctx.tools.items():
            self.assertEqual(tool["toolset"], "pistisai_desktop")
            self.assertEqual(tool["schema"]["name"], name)
            self.assertEqual(tool["schema"]["parameters"]["type"], "object")
            self.assertTrue(callable(tool["handler"]))
        self.assertIn("pre_tool_call", ctx.hooks)

    def test_tool_names_are_not_mistaken_for_screen_or_critical_tools(self):
        for name in ("pistisai_desktop_capabilities", "pistisai_desktop_read",
                     "pistisai_desktop_act"):
            self.assertFalse(self.mod._is_screen_tool(name), msg=name)
            self.assertIsNone(self.mod._on_pre_tool_call(tool_name=name), msg=name)

    def test_tools_are_offered_only_while_a_bridge_exists(self):
        ctx = _Ctx()
        self.mod.register(ctx)
        check = ctx.tools["pistisai_desktop_act"]["check_fn"]
        self.assertFalse(check())
        self._write_bridge()
        self.assertTrue(check())

    def test_registration_falls_back_when_check_fn_is_rejected(self):
        ctx = _Ctx(reject_check_fn=True)
        self.mod.register(ctx)
        self.assertEqual(len(ctx.tools), 3)

    def test_plugin_still_loads_when_hermes_cannot_register_tools(self):
        ctx = _Ctx(with_tools=False)
        self.mod.register(ctx)
        self.assertIn("pre_tool_call", ctx.hooks)
        self.assertFalse(self.mod._register_desktop_tools(ctx))
        # Native computer_use stays blocked, so nothing drives the desktop.
        result = self.mod._on_pre_tool_call(tool_name="computer_use", args={})
        self.assertEqual(result["action"], "block")

    def test_one_failing_registration_does_not_stop_the_others(self):
        ctx = _Ctx(fail_on="pistisai_desktop_read")
        self.mod.register(ctx)
        self.assertEqual(
            sorted(ctx.tools),
            ["pistisai_desktop_act", "pistisai_desktop_capabilities"])

    # -- calls ----------------------------------------------------------------

    def test_without_a_bridge_every_tool_says_unavailable(self):
        for fn, args in ((self.mod._tool_desktop_capabilities, {}),
                         (self.mod._tool_desktop_read, {"kind": "windows"}),
                         (self.mod._tool_desktop_act, {"kind": "click"})):
            out = json.loads(fn(args))
            self.assertFalse(out["ok"])
            self.assertEqual(out["error"], "bridge_unavailable")
        self.assertEqual(self.server.requests, [])

    def test_capabilities_is_a_get_with_the_bearer_token(self):
        self._write_bridge()
        self.server.responses["/api/pistisai/desktop/capabilities"] = (
            200, {"capabilities": {"screen_read": "unsupported"}}, {})
        out = json.loads(self.mod._tool_desktop_capabilities({}))
        self.assertEqual(out["capabilities"]["screen_read"], "unsupported")
        req = self.server.requests[0]
        self.assertEqual(req["method"], "GET")
        self.assertEqual(req["path"], "/api/pistisai/desktop/capabilities")
        self.assertEqual(req["headers"]["authorization"], f"Bearer {TOKEN}")
        self.assertEqual(req["headers"]["x-desktop-harness"], "hermes")

    def test_read_posts_only_the_known_fields(self):
        self._write_bridge()
        self.mod._tool_desktop_read(
            {"kind": "ui_tree", "window": {"id": "w1"}, "junk": 1, "x": None})
        req = self.server.requests[0]
        self.assertEqual(req["method"], "POST")
        self.assertEqual(req["path"], "/api/pistisai/desktop/read")
        self.assertEqual(req["headers"]["content-type"], "application/json")
        self.assertEqual(json.loads(req["body"]),
                         {"kind": "ui_tree", "window": {"id": "w1"}})

    def test_act_posts_a_typed_body_and_returns_the_app_answer(self):
        self._write_bridge()
        self.server.responses["/api/pistisai/desktop/act"] = (
            200, {"ok": False, "landing": "refused", "reason": "approval_denied"}, {})
        out = json.loads(self.mod._tool_desktop_act({
            "kind": "type_text", "target_app": "editor", "target_role": "text",
            "target_name": "body", "text": "hello", "click(1,2)": "x"}))
        self.assertEqual(out["reason"], "approval_denied")
        body = json.loads(self.server.requests[0]["body"])
        self.assertEqual(body, {"kind": "type_text", "target_app": "editor",
                                "target_role": "text", "target_name": "body",
                                "text": "hello"})

    def test_act_waits_long_enough_for_a_person(self):
        self.assertGreater(self.mod._BRIDGE_ACT_TIMEOUT, 360)

    def test_http_errors_become_error_objects_without_the_token(self):
        self._write_bridge()
        self.server.responses["/api/pistisai/desktop/read"] = (
            403, {"error": "forbidden"}, {})
        out = json.loads(self.mod._tool_desktop_read({"kind": "windows"}))
        self.assertEqual(out, {"ok": False, "error": "forbidden", "http_status": 403})
        self.server.responses["/api/pistisai/desktop/read"] = (
            400, {"error": "bad_request"}, {})
        out = json.loads(self.mod._tool_desktop_read({"kind": "nope"}))
        self.assertEqual(out["error"], "bad_request")
        self.assertNotIn(TOKEN, json.dumps(out))

    def test_a_redirect_is_never_followed(self):
        self._write_bridge()
        other = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
        other.requests = []
        other.responses = {}
        thread = threading.Thread(target=other.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(thread.join, 5)
        self.addCleanup(other.server_close)
        self.addCleanup(other.shutdown)
        self.server.responses["/api/pistisai/desktop/capabilities"] = (
            302, {}, {"Location": f"http://127.0.0.1:{other.server_address[1]}/x"})
        out = json.loads(self.mod._tool_desktop_capabilities({}))
        self.assertFalse(out["ok"])
        self.assertEqual(other.requests, [])

    def test_environment_proxies_are_not_used(self):
        self._write_bridge()
        with unittest.mock.patch.dict(os.environ, {
                "HTTP_PROXY": "http://127.0.0.1:9", "http_proxy": "http://127.0.0.1:9"}):
            out = json.loads(self.mod._tool_desktop_capabilities({}))
        self.assertEqual(out, {"ok": True})
        self.assertEqual(len(self.server.requests), 1)

    def test_an_unreachable_app_is_reported_without_details(self):
        self._write_bridge(url="http://127.0.0.1:9")
        out = json.loads(self.mod._tool_desktop_capabilities({}))
        self.assertEqual(out["error"], "bridge_unavailable")
        self.assertNotIn(TOKEN, json.dumps(out))

    # -- the file is not trusted -------------------------------------------

    def test_the_url_must_be_loopback_http(self):
        for url in ("http://example.com:1337", "https://127.0.0.1:1337",
                    "http://192.0.2.1:1337", "http://127.0.0.1.example.com:1",
                    "http://user@127.0.0.1:1337", "http://127.0.0.1:1337/x?y=1",
                    "http://127.0.0.1", "ftp://127.0.0.1:1337", "", None, 5):
            self._write_bridge(url=url)
            self.assertIsNone(self.mod._bridge_config(), msg=repr(url))
        for url in ("http://127.0.0.1:1337", "http://localhost:1337",
                    "http://[::1]:1337"):
            self._write_bridge(url=url)
            self.assertIsNotNone(self.mod._bridge_config(), msg=url)

    def test_a_short_or_wrongly_typed_token_is_refused(self):
        for token in ("short", "", None, 7, [TOKEN], TOKEN + "\n", " " + TOKEN):
            self._write_bridge(token=token)
            self.assertIsNone(self.mod._bridge_config(), msg=repr(token))

    def test_bad_file_contents_mean_no_bridge(self):
        path = self._write_bridge()
        path.write_text("{nope")
        self.assertIsNone(self.mod._bridge_config())
        path.write_text(json.dumps([1]))
        self.assertIsNone(self.mod._bridge_config())
        # Version 2 with a `hermes` client whose token mirrors the top
        # level is the current format and must be accepted.
        self._write_bridge(
            version=2,
            clients=[{"token": TOKEN, "name": "hermes"}],
        )
        self.assertIsNotNone(self.mod._bridge_config())
        # Version 2 without the `hermes` client is rejected: an attacker
        # who can rewrite the file (but not add a real registration) must
        # not be able to make the plugin send a token that belongs to
        # someone else.
        self._write_bridge(
            version=2,
            clients=[{"token": TOKEN, "name": "openclaw"}],
        )
        self.assertIsNone(self.mod._bridge_config())
        # Version 2 where the top-level token does not match the plugin
        # client's token is rejected for the same reason.
        self._write_bridge(
            version=2,
            clients=[{"token": "a" * 40, "name": "hermes"}],
        )
        self.assertIsNone(self.mod._bridge_config())
        path.unlink()
        path.mkdir()
        self.assertIsNone(self.mod._bridge_config())

    def test_a_tampered_url_never_receives_the_token(self):
        self._write_bridge(url="http://192.0.2.1:1337")
        out = json.loads(self.mod._tool_desktop_act({"kind": "click"}))
        self.assertEqual(out["error"], "bridge_unavailable")
        self.assertEqual(self.server.requests, [])

    # -- diagnostics ----------------------------------------------------------

    def _bridge_path(self):
        return Path(self.home.name) / "pistisai" / "desktop-bridge.json"

    def test_diagnostic_missing_file_says_open_the_app(self):
        config, reason = self.mod._bridge_diagnostic()
        self.assertIsNone(config)
        self.assertIn("Open the Pistisai desktop app", reason)
        self.assertIn("desktop-bridge.json", reason)

    def test_diagnostic_invalid_json(self):
        path = self._write_bridge()
        path.write_text("{not json " + TOKEN)
        config, reason = self.mod._bridge_diagnostic()
        self.assertIsNone(config)
        self.assertIn("not valid JSON", reason)
        self.assertNotIn(TOKEN, reason)

    def test_diagnostic_unreadable_file(self):
        path = self._write_bridge()
        path.unlink()
        path.mkdir()
        config, reason = self.mod._bridge_diagnostic()
        self.assertIsNone(config)
        self.assertIn("could not be read", reason)

    def test_diagnostic_non_loopback_and_invalid_urls(self):
        for url in ("http://192.0.2.1:1337", "https://127.0.0.1:1337",
                    "http://127.0.0.1", "http://127.0.0.1:1337/x", "nonsense", 5):
            self._write_bridge(url=url)
            config, reason = self.mod._bridge_diagnostic()
            self.assertIsNone(config, msg=str(url))
            self.assertIn("url/port", reason, msg=str(url))
            self.assertNotIn(TOKEN, reason)

    def test_diagnostic_missing_or_bad_token(self):
        for token in (None, "short", " " + TOKEN, 123):
            path = self._write_bridge(token=token)
            config, reason = self.mod._bridge_diagnostic()
            self.assertIsNone(config, msg=repr(token))
            self.assertIn("token", reason, msg=repr(token))
            if isinstance(token, str):
                self.assertNotIn(token.strip() or "\0", reason)
        data = json.loads(path.read_text())
        del data["token"]
        path.write_text(json.dumps(data))
        self.assertIn("token", self.mod._bridge_diagnostic()[1])

    def test_diagnostic_valid_config_and_unchanged_wrappers(self):
        self._write_bridge()
        config, reason = self.mod._bridge_diagnostic()
        self.assertIsNone(reason)
        self.assertEqual(config, (f"http://127.0.0.1:{self.port}", TOKEN))
        self.assertEqual(self.mod._bridge_config(), config)
        self.assertIs(self.mod._bridge_available(), True)

    def test_unavailable_is_logged_once_per_reason_and_cleared_when_ok(self):
        with self.assertLogs(self.mod._log, level="WARNING") as cm:
            for _ in range(3):
                self.assertFalse(self.mod._bridge_available())
        self.assertEqual(len(cm.records), 1)
        self.assertIn("Open the Pistisai desktop app", cm.output[0])
        # A different reason logs again.
        self._write_bridge().write_text("oops")
        with self.assertLogs(self.mod._log, level="WARNING") as cm:
            self.assertFalse(self.mod._bridge_available())
            self.assertFalse(self.mod._bridge_available())
        self.assertEqual(len(cm.records), 1)
        self.assertIn("not valid JSON", cm.output[0])
        # Available again: state clears, and the same reason logs anew.
        self._write_bridge()
        self.assertTrue(self.mod._bridge_available())
        self.assertIsNone(self.mod._bridge_logged_reason)
        self._bridge_path().unlink()
        with self.assertLogs(self.mod._log, level="WARNING") as cm:
            self.assertFalse(self.mod._bridge_available())
        self.assertEqual(len(cm.records), 1)

    def test_logs_and_diagnostics_never_contain_the_token(self):
        cases = (
            {"url": "http://192.0.2.1:1337"},
            {"url": "ftp://127.0.0.1:1"},
            {"version": 9},
            {"version": 2, "clients": [{"name": "hermes", "token": "x" * 40}]},
        )
        for overrides in cases:
            self._write_bridge(**overrides)
            with self.assertLogs(self.mod._log, level="WARNING") as cm:
                self.mod._bridge_logged_reason = None
                self.assertFalse(self.mod._bridge_available())
            self.assertNotIn(TOKEN, "\n".join(cm.output))
            self.assertNotIn(TOKEN, self.mod._bridge_diagnostic()[1])
            out = self.mod._tool_desktop_act({"kind": "click"})
            self.assertNotIn(TOKEN, out)

    def test_tool_call_returns_the_actionable_diagnostic(self):
        out = json.loads(self.mod._tool_desktop_capabilities({}))
        self.assertEqual(out["error"], "bridge_unavailable")
        self.assertIn("Open the Pistisai desktop app", out["message"])
        self._write_bridge(url="http://192.0.2.1:1337")
        out = json.loads(self.mod._tool_desktop_read({"kind": "windows"}))
        self.assertEqual(out["error"], "bridge_unavailable")
        self.assertIn("url/port", out["message"])
        self.assertNotIn(TOKEN, json.dumps(out))
        self.assertEqual(self.server.requests, [])


if __name__ == "__main__":
    unittest.main()
