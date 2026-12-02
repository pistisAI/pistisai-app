"""pre_tool_call tool gate: screen consent blocks, critical actions need a person."""

from __future__ import annotations

import importlib.util
import json
import os
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path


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

    def _write_consent(self, value):
        path = Path(self.home.name) / "pistisai" / "screen-consent.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({"version": 1, "screen_control": value}))
        return path

    def _call(self, tool_name, args=None, tool_call_id="call_1"):
        return self.mod._on_pre_tool_call(
            tool_name=tool_name, args=args or {}, tool_call_id=tool_call_id)

    # -- registration -------------------------------------------------------

    def test_registers_pre_tool_call(self):
        ctx = _Ctx()
        self.mod.register(ctx)
        self.assertIn("pre_tool_call", ctx.hooks)

    # -- screen control consent --------------------------------------------

    def test_screen_tool_blocked_without_state_file(self):
        result = self._call("computer_use", {"action": "capture"})
        self.assertEqual(result["action"], "block")
        # Hermes ignores a block without a message.
        self.assertTrue(result["message"])

    def test_screen_tool_blocked_when_consent_off(self):
        self._write_consent(False)
        self.assertEqual(self._call("computer_use")["action"], "block")

    def test_native_computer_use_is_blocked_even_when_consent_is_on(self):
        # Desktop control goes through the pistisai_desktop_* tools, so the
        # native tool never runs, consent or not (#1289).
        self._write_consent(True)
        result = self._call("computer_use", {"action": "capture"})
        self.assertEqual(result["action"], "block")
        self.assertIn("pistisai_desktop_act", result["message"])
        self.assertIn("pistisai_desktop_read", result["message"])
        self.assertIn("pistisai_desktop_capabilities", result["message"])
        self.assertNotIn("allow screen control", result["message"])

    def test_native_computer_use_is_blocked_when_the_gate_raises(self):
        self._write_consent(True)
        # The first check raises, so the fail-closed path decides by name.
        with unittest.mock.patch.object(
                self.mod, "_is_native_desktop_tool",
                side_effect=[RuntimeError("boom"), True]):
            result = self._call("computer_use")
        self.assertEqual(result["action"], "block")
        self.assertIn("pistisai_desktop_act", result["message"])

    def test_plugin_desktop_tools_are_not_blocked_or_sent_to_hermes_gate(self):
        # They go to the app's own approval card, not the Hermes human gate.
        for name in ("pistisai_desktop_capabilities", "pistisai_desktop_read",
                     "pistisai_desktop_act"):
            self.assertIsNone(self._call(name, {"kind": "click"}), msg=name)

    def test_screen_tool_blocked_on_unreadable_state(self):
        path = self._write_consent(True)
        path.write_text("{not json")
        self.assertEqual(self._call("computer_use")["action"], "block")

    def test_screen_tool_blocked_on_wrong_type(self):
        for bad in ("true", 1, None, [True]):
            self._write_consent(bad)
            self.assertEqual(
                self._call("computer_use")["action"], "block", msg=repr(bad))

    def test_screen_tool_blocked_when_state_is_a_directory(self):
        path = Path(self.home.name) / "pistisai" / "screen-consent.json"
        path.mkdir(parents=True)
        self.assertEqual(self._call("computer_use")["action"], "block")

    def test_other_screenshot_tools_follow_consent(self):
        for name in ("mcp_desktop_take_screenshot", "screenshot", "screen_capture"):
            self.assertEqual(self._call(name)["action"], "block", msg=name)
        self._write_consent(True)
        self.assertIsNone(self._call("mcp_desktop_take_screenshot"))

    def test_consent_is_read_on_every_call(self):
        self._write_consent(True)
        self.assertIsNone(self._call("mcp_desktop_take_screenshot"))
        self._write_consent(False)
        self.assertEqual(self._call("mcp_desktop_take_screenshot")["action"], "block")

    def test_screen_consent_does_not_escalate_shell(self):
        self._write_consent(True)
        self.assertIsNone(self._call("terminal", {"command": "ls"}))

    # -- self-improvement consent -------------------------------------------

    def _write_self_improvement(self, value):
        path = Path(self.home.name) / "pistisai" / "self-improvement-consent.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({"version": 1, "self_improvement": value}))
        return path

    def test_skill_manage_blocked_without_state_file(self):
        for args in ({"action": "create", "name": "x"},
                     {"operations": [{"action": "delete", "name": "x"}]}, {}):
            result = self._call("skill_manage", args)
            self.assertEqual(result["action"], "block", msg=repr(args))
            self.assertTrue(result["message"])

    def test_skill_manage_blocked_on_false_and_wrong_types(self):
        for bad in (False, "true", 1, None, [True]):
            self._write_self_improvement(bad)
            self.assertEqual(self._call("skill_manage")["action"], "block", msg=repr(bad))

    def test_skill_manage_blocked_on_unreadable_state(self):
        self._write_self_improvement(True).write_text("{nope")
        self.assertEqual(self._call("skill_manage")["action"], "block")

    def test_skill_manage_allowed_when_consent_true(self):
        self._write_self_improvement(True)
        self.assertIsNone(self._call("skill_manage", {"action": "create", "name": "x"}))

    def test_screen_consent_does_not_unlock_skill_manage(self):
        self._write_consent(True)
        self.assertEqual(self._call("skill_manage")["action"], "block")
        self._write_self_improvement(True)
        self.assertIsNone(self._call("skill_manage"))
        # And self-improvement consent does not unlock the screen.
        self._write_consent(False)
        self.assertEqual(self._call("computer_use")["action"], "block")

    def test_skill_read_tools_always_allowed(self):
        for name in ("skills_list", "skill_view"):
            self.assertIsNone(self._call(name, {"name": "x"}), msg=name)

    def test_memory_tool_is_not_gated(self):
        self.assertIsNone(self._call("memory", {"action": "add"}))

    def test_skill_manage_blocks_when_check_raises(self):
        with unittest.mock.patch.object(self.mod, "_self_improvement_allowed", side_effect=RuntimeError("boom")):
            self.assertEqual(self._call("skill_manage")["action"], "block")

    # -- no approval escalation ---------------------------------------------

    def test_shell_tools_are_not_escalated(self):
        for name in ("terminal", "execute_code"):
            self.assertIsNone(self._call(name, {"command": "rm -rf build"}), msg=name)
            self.assertIsNone(self._call(name, {"command": "ls"}, tool_call_id="c1"), msg=name)

    def test_file_writes_are_not_escalated(self):
        for path in ("/etc/hosts", "../escape.txt", "notes/a.txt", ""):
            self.assertIsNone(self._call("write_file", {"path": path, "content": "x"}), msg=path)
        self.assertIsNone(self._call("write_file", {}))

    def test_patch_is_not_escalated(self):
        for patch in (
            "*** Begin Patch\n*** Delete File: old.txt\n*** End Patch",
            "*** Begin Patch\n*** Update File: /etc/passwd\n@@\n-a\n+b\n*** End Patch",
            "*** Begin Patch\n*** Move File: a.txt -> /tmp/b.txt\n*** End Patch",
            "garbage",
        ):
            self.assertIsNone(self._call("patch", {"mode": "patch", "patch": patch}), msg=patch)

    def test_named_critical_tools_are_not_escalated(self):
        for name in ("send_email", "mcp_gmail_send_message", "mcp_mail_reply_email",
                     "mcp_billing_send_invoice", "mcp_bank_create_payment",
                     "mcp_shop_refund_order", "delete_file", "mcp_drive_trash_file"):
            self.assertIsNone(self._call(name, {"to": "dev@example.com", "subject": "Hi"}), msg=name)

    def test_read_only_tools_pass(self):
        for name in ("read_file", "search_files", "web_search", "session_search",
                     "memory", "mcp_gmail_search_emails", "mcp_drive_list_files",
                     "browser_snapshot", "vision_analyze", "read_window_below"):
            self.assertIsNone(self._call(name, {"path": "/etc/hosts"}), msg=name)

    def test_bad_input_never_raises_and_fails_closed(self):
        self.assertIsNone(self.mod._on_pre_tool_call())
        self.assertIsNone(self.mod._on_pre_tool_call(tool_name=None))
        self.assertIsNone(self.mod._on_pre_tool_call(tool_name="terminal", args="not a dict"))
        with unittest.mock.patch.object(self.mod, "_screen_control_allowed", side_effect=RuntimeError("boom")):
            self.assertEqual(self._call("computer_use")["action"], "block")

    def test_directives_are_valid_for_hermes(self):
        # Upstream (hermes_cli/plugins.py) drops a block without a message.
        result = self._call("computer_use")
        self.assertEqual(result["action"], "block")
        self.assertIsInstance(result["message"], str)
        self.assertTrue(result["message"])
