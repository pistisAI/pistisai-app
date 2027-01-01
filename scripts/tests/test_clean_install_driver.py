#!/usr/bin/env python3
"""Regression tests for OCR-driven onboarding navigation."""

import subprocess
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

from scripts.release.ci import clean_install_driver as driver


class OcrPhraseTest(unittest.TestCase):
    def test_find_matches_a_multiword_button_label_and_combines_its_box(self):
        rows = [
            "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext",
            "5\t1\t1\t1\t1\t1\t200\t300\t50\t30\t95\tSet",
            "5\t1\t1\t1\t1\t2\t260\t300\t70\t30\t95\tup",
            "5\t1\t1\t1\t1\t3\t340\t300\t100\t30\t95\tlater",
        ]
        ocr = driver.Ocr(Path("mock-screen.png"))
        ocr._scale = 2
        with (
            patch.object(driver.Ocr, "_prepare", return_value=Path("mock-screen@2x.png")),
            patch.object(
                driver,
                "_run",
                return_value=subprocess.CompletedProcess(
                    ["tesseract"], 0, stdout="\n".join(rows), stderr=""
                ),
            ),
        ):
            boxes = ocr.find(r"Set up later", max_results=1)

        self.assertEqual(len(boxes), 1)
        self.assertEqual((boxes[0].x, boxes[0].y, boxes[0].w, boxes[0].h), (100, 150, 120, 15))

    def test_step_number_normalizes_common_ocr_substitution(self):
        rows = [
            "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext",
            "5\t1\t1\t1\t1\t1\t10\t10\t100\t20\t95\tStep",
            "5\t1\t1\t1\t1\t2\t120\t10\t30\t20\t95\tlof",
            "5\t1\t1\t1\t1\t3\t160\t10\t20\t20\t95\t8",
        ]
        ocr = driver.Ocr(Path("mock-screen.png"))
        with (
            patch.object(driver.Ocr, "_prepare", return_value=Path("mock-screen@2x.png")),
            patch.object(
                driver,
                "_run",
                return_value=subprocess.CompletedProcess(
                    ["tesseract"], 0, stdout="\n".join(rows), stderr=""
                ),
            ),
        ):
            self.assertEqual(ocr.step(), (1, 8))


class NavigationTest(unittest.TestCase):
    def test_waits_for_chat_and_prefers_detected_skip_button(self):
        ui = Mock()
        ui.size.return_value = (1280, 800)
        skip = driver.Box(36, 762, 80, 14)
        field = driver.Box(400, 730, 200, 30)
        welcome = Mock()
        welcome.step.return_value = None
        welcome.text.return_value = 'Welcome to Pistisai'
        welcome.find.return_value = []
        wizard = Mock()
        wizard.step.return_value = (1, 8)
        wizard.find.return_value = [skip]
        chat = Mock()
        chat.step.return_value = None
        chat.text.return_value = 'Message Agent'
        chat.find.return_value = [field]
        with (
            patch.object(driver, 'Ocr', side_effect=[welcome, wizard, chat, chat]),
            patch.object(driver.time, 'sleep'),
        ):
            self.assertEqual(driver.drive(ui, 'probe', Path('.'), 5), 0)
        ui.click_xy.assert_not_called()
        self.assertEqual(ui.click_box.call_args_list, [call(skip), call(field)])
        ui.type.assert_called_once_with('probe')
        ui.key.assert_called_once_with('Return')


if __name__ == "__main__":
    unittest.main()
