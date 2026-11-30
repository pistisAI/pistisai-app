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

    def test_screen_consent_does_not_unlock_critical_tools(self):
        self._write_consent(True)
        self.assertEqual(self._call("terminal", {"command": "ls"})["action"], "approve")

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

    # -- critical actions ---------------------------------------------------

    def test_shell_tools_need_approval(self):
        for name in ("terminal", "execute_code"):
            result = self._call(name, {"command": "rm -rf build"})
            self.assertEqual(result["action"], "approve", msg=name)
            self.assertTrue(result["message"].startswith("[shell] "))

    def test_shell_preview_carries_the_command(self):
        result = self._call("terminal", {"command": "echo hello"})
        self.assertEqual(result["message"], "[shell] echo hello")

    def test_write_outside_workspace_needs_approval(self):
        result = self._call("write_file", {"path": "/etc/hosts", "content": "x"})
        self.assertEqual(result["action"], "approve")
        self.assertTrue(result["message"].startswith("[file_write] "))
        # The file content is never put into the approval text.
        self.assertNotIn("content", result["message"])

    def test_write_inside_workspace_passes(self):
        target = os.path.join(self.workspace.name, "notes", "a.txt")
        self.assertIsNone(self._call("write_file", {"path": target, "content": "x"}))
        self.assertIsNone(self._call("write_file", {"path": "notes/a.txt", "content": "x"}))

    def test_dotdot_escape_needs_approval(self):
        result = self._call("write_file", {"path": "../escape.txt", "content": "x"})
        self.assertEqual(result["action"], "approve")

    def test_write_without_path_needs_approval(self):
        self.assertEqual(self._call("write_file", {})["action"], "approve")

    def test_symlink_out_of_workspace_needs_approval(self):
        outside = tempfile.TemporaryDirectory()
        self.addCleanup(outside.cleanup)
        link = os.path.join(self.workspace.name, "link")
        os.symlink(outside.name, link)
        result = self._call("write_file", {"path": "link/a.txt", "content": "x"})
        self.assertEqual(result["action"], "approve")

    def test_patch_delete_is_a_delete(self):
        patch = "*** Begin Patch\n*** Delete File: old.txt\n*** End Patch"
        result = self._call("patch", {"mode": "patch", "patch": patch})
        self.assertEqual(result["action"], "approve")
        self.assertTrue(result["message"].startswith("[delete] "))

    def test_patch_inside_workspace_passes(self):
        self.assertIsNone(self._call(
            "patch", {"path": "a.txt", "old_string": "a", "new_string": "b"}))
        patch = "*** Begin Patch\n*** Update File: src/a.txt\n@@\n-a\n+b\n*** End Patch"
        self.assertIsNone(self._call("patch", {"mode": "patch", "patch": patch}))

    def test_patch_outside_workspace_needs_approval(self):
        patch = "*** Begin Patch\n*** Update File: /etc/passwd\n@@\n-a\n+b\n*** End Patch"
        result = self._call("patch", {"mode": "patch", "patch": patch})
        self.assertTrue(result["message"].startswith("[file_write] "))

    def test_patch_move_out_of_workspace_needs_approval(self):
        patch = "*** Begin Patch\n*** Move File: a.txt -> /tmp/b.txt\n*** End Patch"
        result = self._call("patch", {"mode": "patch", "patch": patch})
        self.assertEqual(result["action"], "approve")

    def test_unparseable_patch_needs_approval(self):
        result = self._call("patch", {"mode": "patch", "patch": "garbage"})
        self.assertEqual(result["action"], "approve")

    def test_named_critical_tools(self):
        cases = {
            "send_email": "email_send",
            "mcp_gmail_send_message": "email_send",
            "mcp_mail_reply_email": "email_send",
            "mcp_billing_send_invoice": "email_send",
            "mcp_bank_create_payment": "payment",
            "mcp_shop_refund_order": "payment",
            "delete_file": "delete",
            "mcp_drive_trash_file": "delete",
        }
        for name, category in cases.items():
            result = self._call(name, {"to": "dev@example.com", "subject": "Hi"})
            self.assertEqual(result["action"], "approve", msg=name)
            self.assertTrue(
                result["message"].startswith(f"[{category}] "), msg=f"{name}: {result['message']}")

    def test_email_preview_has_recipient_and_subject_but_not_body(self):
        result = self._call("send_email", {
            "to": "dev@example.com", "subject": "Hello", "body": "secret text"})
        self.assertIn("to=dev@example.com", result["message"])
        self.assertIn("subject=Hello", result["message"])
        self.assertNotIn("secret", result["message"])

    def test_read_only_tools_pass(self):
        for name in ("read_file", "search_files", "web_search", "session_search",
                     "memory", "mcp_gmail_search_emails", "mcp_drive_list_files",
                     "browser_snapshot", "vision_analyze", "read_window_below"):
            self.assertIsNone(self._call(name, {"path": "/etc/hosts"}), msg=name)

    def test_approval_rule_is_unique_per_call(self):
        a = self._call("terminal", {"command": "ls"}, tool_call_id="call_a")
        b = self._call("terminal", {"command": "ls"}, tool_call_id="call_b")
        self.assertNotEqual(a["rule_key"], b["rule_key"])
        c = self._call("terminal", {"command": "ls"}, tool_call_id="")
        d = self._call("terminal", {"command": "ls"}, tool_call_id="")
        self.assertNotEqual(c["rule_key"], d["rule_key"])

    def test_bad_input_never_raises_and_fails_closed(self):
        self.assertIsNone(self.mod._on_pre_tool_call())
        self.assertIsNone(self.mod._on_pre_tool_call(tool_name=None))
        self.assertEqual(
            self.mod._on_pre_tool_call(tool_name="terminal", args="not a dict")["action"],
            "approve")
        with unittest.mock.patch.object(self.mod, "_screen_control_allowed", side_effect=RuntimeError("boom")):
            self.assertEqual(self._call("computer_use")["action"], "block")
        with unittest.mock.patch.object(self.mod, "_preview", side_effect=RuntimeError("boom")):
            self.assertEqual(self._call("terminal", {"command": "ls"})["action"], "approve")

    def test_directives_are_valid_for_hermes(self):
        # Upstream (hermes_cli/plugins.py) drops a block without a message and
        # reads a string rule_key. Keep every directive inside that contract.
        for result in (
            self._call("computer_use"),
            self._call("terminal", {"command": "ls"}),
        ):
            self.assertIn(result["action"], ("block", "approve"))
            if result["action"] == "block":
                self.assertIsInstance(result["message"], str)
                self.assertTrue(result["message"])
            else:
                self.assertIsInstance(result["rule_key"], str)


if __name__ == "__main__":
    unittest.main()
