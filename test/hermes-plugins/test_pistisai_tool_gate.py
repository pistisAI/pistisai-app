"""pre_tool_call tool gate.

Consent is answered by the desktop app over the loopback bridge, never read
from a file the agent can write (#1532), and the irreversible categories —
send, payment, delete — are gated the same way (#1533).
"""

from __future__ import annotations

import importlib.util
import json
import os
import sys
import tempfile
import threading
import unittest
import unittest.mock
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

TOKEN = "poc-throwaway-bridge-token-0123456789"


def _load_plugin():
    root = Path(__file__).resolve().parents[2]
    path = root / "assets" / "pistisai" / "hermes" / "plugins" / "pistisai" / "__init__.py"
    spec = importlib.util.spec_from_file_location("pistisai_plugin_tool_gate", path)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules["pistisai_plugin_tool_gate"] = mod
    spec.loader.exec_module(mod)
    return mod


class _Ctx:
    def __init__(self):
        self.hooks = {}

    def register_hook(self, name, fn):
        self.hooks[name] = fn

    def register_platform_handler(self, *_args, **_kwargs):
        pass


class _FakeApp:
    """A loopback stand-in for the desktop app's consent route."""

    def __init__(self):
        self.allowed: dict[str, bool] = {}
        self.seen: list[str] = []
        self.token = TOKEN
        app = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *_args):
                pass

            def do_GET(self):  # noqa: N802
                app.seen.append(self.path)
                if self.headers.get("Authorization") != f"Bearer {app.token}":
                    body = json.dumps({"ok": False, "error": "unauthorized"}).encode()
                    self.send_response(401)
                else:
                    key = self.path.rsplit("/", 1)[-1]
                    body = json.dumps(
                        {"ok": True, "key": key,
                         "allowed": bool(app.allowed.get(key, False))}
                    ).encode()
                    self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    @property
    def url(self):
        return f"http://127.0.0.1:{self.port}"

    def stop(self):
        self.server.shutdown()
        self.server.server_close()


class ToolGateTest(unittest.TestCase):
    def setUp(self):
        self.mod = _load_plugin()
        self.home = tempfile.TemporaryDirectory()
        self.workspace = tempfile.TemporaryDirectory()
        self.addCleanup(self.home.cleanup)
        self.addCleanup(self.workspace.cleanup)
        env = unittest.mock.patch.dict(os.environ, {
            "HERMES_HOME": self.home.name,
            "TERMINAL_CWD": self.workspace.name,
        })
        env.start()
        self.addCleanup(env.stop)
        self.app = None

    def _start_app(self, **allowed):
        self.app = _FakeApp()
        self.app.allowed.update(allowed)
        self.addCleanup(self.app.stop)
        path = Path(self.home.name) / "pistisai" / "desktop-bridge.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({
            "version": 1,
            "url": self.app.url,
            "token": TOKEN,
        }))
        return self.app

    def _call(self, tool_name, args=None, tool_call_id="call_1"):
        return self.mod._on_pre_tool_call(
            tool_name=tool_name, args=args or {}, tool_call_id=tool_call_id)

    # -- registration -------------------------------------------------------

    def test_registers_pre_tool_call(self):
        ctx = _Ctx()
        self.mod.register(ctx)
        self.assertIn("pre_tool_call", ctx.hooks)

    # -- consent comes from the app, never from a file ----------------------

    def test_consent_file_no_longer_grants_anything(self):
        """The old state file must not open the gate (#1532)."""
        path = Path(self.home.name) / "pistisai" / "screen-consent.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({"version": 1, "screen_control": True}))
        self.assertEqual(self._call("mcp_desktop_take_screenshot")["action"], "block")

    def test_no_bridge_means_blocked(self):
        for name in ("mcp_desktop_take_screenshot", "skill_manage", "send_email"):
            self.assertEqual(self._call(name)["action"], "block", msg=name)

    def test_bridge_error_means_blocked(self):
        app = self._start_app()
        app.token = "a-different-token-0123456789abcdef"  # every call is 401
        self.assertEqual(self._call("mcp_desktop_take_screenshot")["action"], "block")
        self.assertEqual(self._call("skill_manage")["action"], "block")

    # -- screen control -----------------------------------------------------

    def test_native_computer_use_is_blocked_even_when_consent_is_on(self):
        # Desktop control goes through the pistisai_desktop_* tools (#1289).
        self._start_app(screen_control=True)
        result = self._call("computer_use", {"action": "capture"})
        self.assertEqual(result["action"], "block")
        self.assertIn("pistisai_desktop_act", result["message"])
        self.assertNotIn("allow screen control", result["message"])

    def test_native_computer_use_is_blocked_when_the_gate_raises(self):
        self._start_app(screen_control=True)
        with unittest.mock.patch.object(
                self.mod, "_is_native_desktop_tool",
                side_effect=[RuntimeError("boom"), True]):
            result = self._call("computer_use")
        self.assertEqual(result["action"], "block")
        self.assertIn("pistisai_desktop_act", result["message"])

    def test_plugin_desktop_tools_are_not_blocked(self):
        self._start_app()
        for name in ("pistisai_desktop_capabilities", "pistisai_desktop_read",
                     "pistisai_desktop_act"):
            self.assertIsNone(self._call(name, {"kind": "click"}), msg=name)

    def test_other_screenshot_tools_follow_consent(self):
        app = self._start_app(screen_control=False)
        for name in ("mcp_desktop_take_screenshot", "screenshot", "screen_capture"):
            self.assertEqual(self._call(name)["action"], "block", msg=name)
        app.allowed["screen_control"] = True
        self.assertIsNone(self._call("mcp_desktop_take_screenshot"))

    def test_consent_is_read_on_every_call(self):
        app = self._start_app(screen_control=True)
        self.assertIsNone(self._call("mcp_desktop_take_screenshot"))
        app.allowed["screen_control"] = False
        self.assertEqual(self._call("mcp_desktop_take_screenshot")["action"], "block")

    def test_screen_consent_does_not_escalate_shell(self):
        self._start_app(screen_control=True)
        self.assertIsNone(self._call("terminal", {"command": "ls"}))

    # -- self-improvement ---------------------------------------------------

    def test_skill_manage_blocked_without_consent(self):
        self._start_app(self_improvement=False)
        result = self._call("skill_manage", {"action": "create", "name": "x"})
        self.assertEqual(result["action"], "block")
        self.assertTrue(result["message"])

    def test_skill_manage_allowed_when_consent_true(self):
        self._start_app(self_improvement=True)
        self.assertIsNone(
            self._call("skill_manage", {"action": "create", "name": "x"}))

    def test_screen_consent_does_not_unlock_skill_manage(self):
        app = self._start_app(screen_control=True, self_improvement=False)
        self.assertEqual(self._call("skill_manage")["action"], "block")
        app.allowed["self_improvement"] = True
        self.assertIsNone(self._call("skill_manage"))
        app.allowed["screen_control"] = False
        self.assertEqual(self._call("computer_use")["action"], "block")

    def test_skill_read_tools_always_allowed(self):
        for name in ("skills_list", "skill_view"):
            self.assertIsNone(self._call(name, {"name": "x"}), msg=name)

    def test_memory_tool_is_not_gated(self):
        self.assertIsNone(self._call("memory", {"action": "add"}))

    def test_skill_manage_blocks_when_check_raises(self):
        self._start_app(self_improvement=True)
        with unittest.mock.patch.object(
                self.mod, "_self_improvement_allowed",
                side_effect=RuntimeError("boom")):
            self.assertEqual(self._call("skill_manage")["action"], "block")

    # -- irreversible categories (#1533) ------------------------------------

    CRITICAL = (
        "send_email", "mcp_gmail_send_message", "mcp_mail_reply_email",
        "mcp_billing_send_invoice", "mcp_bank_create_payment",
        "mcp_shop_refund_order", "delete_file", "mcp_drive_trash_file",
    )

    def test_critical_tools_blocked_without_consent(self):
        self._start_app(email_send=False, payment=False, delete=False)
        for name in self.CRITICAL:
            result = self._call(name, {"to": "x@example.com"})
            self.assertEqual(result["action"], "block", msg=name)
            self.assertTrue(result["message"], msg=name)

    def test_email_send_allowed_only_with_its_own_consent(self):
        app = self._start_app(email_send=True, payment=False, delete=False)
        for name in ("send_email", "mcp_gmail_send_message",
                     "mcp_mail_reply_email", "mcp_billing_send_invoice"):
            self.assertIsNone(self._call(name), msg=name)
        for name in ("mcp_bank_create_payment", "delete_file"):
            self.assertEqual(self._call(name)["action"], "block", msg=name)
        app.allowed["payment"] = True
        self.assertIsNone(self._call("mcp_bank_create_payment"))

    def test_delete_allowed_only_with_its_own_consent(self):
        self._start_app(delete=True, email_send=False, payment=False)
        for name in ("delete_file", "mcp_drive_trash_file"):
            self.assertIsNone(self._call(name), msg=name)
        self.assertEqual(self._call("send_email")["action"], "block")

    def test_consent_is_requested_by_category_name(self):
        app = self._start_app()
        self._call("send_email")
        self._call("delete_file")
        self.assertTrue(
            any(p.endswith("/consent/email_send") for p in app.seen), app.seen)
        self.assertTrue(
            any(p.endswith("/consent/delete") for p in app.seen), app.seen)

    def test_shell_and_file_writes_stay_ungated(self):
        self._start_app()
        for name in ("terminal", "execute_code"):
            self.assertIsNone(self._call(name, {"command": "ls"}), msg=name)
        for path in ("/etc/hosts", "notes/a.txt"):
            self.assertIsNone(
                self._call("write_file", {"path": path, "content": "x"}), msg=path)

    def test_read_only_tools_pass(self):
        self._start_app()
        for name in ("read_file", "search_files", "web_search", "session_search",
                     "memory", "mcp_gmail_search_emails", "mcp_drive_list_files",
                     "browser_snapshot", "vision_analyze", "read_window_below"):
            self.assertIsNone(self._call(name, {"path": "/etc/hosts"}), msg=name)

    # -- robustness ---------------------------------------------------------

    def test_bad_input_never_raises(self):
        self.assertIsNone(self.mod._on_pre_tool_call())
        self.assertIsNone(self.mod._on_pre_tool_call(tool_name=None))
        self.assertIsNone(
            self.mod._on_pre_tool_call(tool_name="terminal", args="not a dict"))

    def test_directives_are_valid_for_hermes(self):
        result = self._call("computer_use")
        self.assertEqual(result["action"], "block")
        self.assertIsInstance(result["message"], str)
        self.assertTrue(result["message"])


if __name__ == "__main__":
    unittest.main()
