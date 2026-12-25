#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""旧配置读取入口静态边界规则的自测。"""

from __future__ import annotations

import unittest
from unittest import mock
from pathlib import Path

import config_read_check

ROOT = Path(__file__).resolve().parents[1]


class ConfigReadCheckTests(unittest.TestCase):
    def test_flags_all_legacy_read_entries(self) -> None:
        expressions = [
            'Config.GetHotkey("x")',
            'Config.GetImportant("x")',
            'Config.GetCustom("x")',
            "Config.AllHotkeys",
            "Config.AllImportant",
            "Config.AllCustom",
            "Config.AllCustomHotkeys",
            "Config.ReadHotkeyFromIni(\"x\")",
            "Config.ReadImportantFromIni(\"x\")",
            "Config.ReadCustomFromIni(\"x\")",
            "Config.ReadCustomHotkeys()",
            "Config.LoadFromIni()",
            "Config.CustomHotkeyCount()",
            "Config.ReadStartupLanguage()",
        ]
        for expression in expressions:
            with self.subTest(expression=expression):
                violations = config_read_check.scan_source(
                    "lib/core/example.ahk", f"value := {expression}\n"
                )
                self.assertEqual(len(violations), 1)

    def test_flags_legacy_working_copy_fields(self) -> None:
        expressions = [
            "Config._HotkeySettings",
            "Config._ImportantSettings",
            "Config._CustomSettings",
            "Config._CustomHotkeySettings",
            "Config._IsLoaded",
        ]
        for expression in expressions:
            with self.subTest(expression=expression):
                violations = config_read_check.scan_source(
                    "lib/core/example.ahk", f"value := {expression}\n"
                )
                self.assertEqual(len(violations), 1)

    def test_flags_legacy_working_copy_writes(self) -> None:
        expressions = [
            'Config.SetHotkey("x", "a")',
            'Config.SetImportant("x", "1")',
            'Config.SetCustom("x", "1")',
            "Config.AddCustomHotkey()",
            "Config.RemoveCustomHotkeyAt(1)",
            'Config.SetCustomHotkeyField(1, "Key", "a")',
            "Config.ResetHotkeyToDefaults()",
            "Config.SaveHotkeysToIni()",
            "Config.ReplaceWorkingCopy(draft)",
            "Config.SaveToIni(settings)",
            "Config.LoadDefaults()",
        ]
        for expression in expressions:
            with self.subTest(expression=expression):
                violations = config_read_check.scan_source(
                    "lib/ui/example.ahk", f"value := {expression}\n"
                )
                self.assertEqual(len(violations), 1)

    def test_reports_line_number_and_member(self) -> None:
        violations = config_read_check.scan_source(
            "lib/core/example.ahk",
            'line := "ok"\nvalue := Config.ReadImportantFromIni("Language")\n',
        )
        self.assertEqual(violations, [(2, "ReadImportantFromIni")])

    def test_matches_ahk_case_insensitive_identifiers(self) -> None:
        violations = config_read_check.scan_source(
            "lib/core/example.ahk", 'value := config.getimportant("x")\n'
        )
        self.assertEqual(len(violations), 1)

    def test_flags_member_access_split_across_lines(self) -> None:
        violations = config_read_check.scan_source(
            "lib/core/example.ahk", 'value := Config\n    .GetImportant("x")\n'
        )
        self.assertEqual(violations, [(1, "GetImportant")])

    def test_allows_config_storage(self) -> None:
        source = "\n".join(
            [
                'value := Config.GetImportant("x")',
                "return Config.AllHotkeys",
                "copy := Config._HotkeySettings",
                "loaded := Config._IsLoaded",
                'Config.SaveToIni(settings)',
            ]
        )
        self.assertEqual(config_read_check.scan_source("lib/base/config.ahk", source), [])

    def test_rejects_legacy_reads_from_settings_service(self) -> None:
        self.assertEqual(config_read_check.LEGACY_READ_WHITELIST, set())
        self.assertEqual(
            config_read_check.scan_source(
                "lib/core/settings/settings_service.ahk",
                'value := Config.GetImportant("x")\n',
            ),
            [(1, "GetImportant")],
        )

    def test_allows_initial_store_load_only_inside_initialize(self) -> None:
        source = "\n".join(
            [
                "class SettingsService {",
                "    static Initialize() {",
                "        values := Config.LoadSettings()",
                "    }",
                "    static Later() {",
                "        values := Config.LoadSettings()",
                "    }",
                "}",
            ]
        )
        self.assertEqual(
            config_read_check.scan_source(
                "lib/core/settings/settings_service.ahk", source
            ),
            [(6, "LoadSettings")],
        )
        for rel_path in ("lib/core/example.ahk", "main.ahk"):
            with self.subTest(rel_path=rel_path):
                self.assertEqual(
                    config_read_check.scan_source(rel_path, source),
                    [(3, "LoadSettings"), (6, "LoadSettings")],
                )

    def test_ignores_comments_string_literals_and_lookalike_names(self) -> None:
        source = "\n".join(
            [
                '; value := Config.GetImportant("x")',
                'message := "Config.GetImportant(x)"',
                'value := OtherConfig.GetImportant("x")',
                'value := "not ; a comment" Config.ReadImportantFromIni("x")',
            ]
        )
        violations = config_read_check.scan_source("lib/core/example.ahk", source)
        self.assertEqual(violations, [(4, "ReadImportantFromIni")])

    def test_ignores_block_comments_and_continuation_strings(self) -> None:
        source = "\n".join(
            [
                "/*",
                'value := Config.GetImportant("x")',
                "*/",
                'message := "',
                "(",
                'Config.GetImportant("x")',
                ')"',
                'value := Config.GetImportant("real")',
            ]
        )
        violations = config_read_check.scan_source("lib/core/example.ahk", source)
        self.assertEqual(violations, [(8, "GetImportant")])

    def test_allows_new_storage_pre_read_and_non_setting_queries(self) -> None:
        source = "\n".join(
            [
                "locale := Config.ReadStartupLanguage()",
                "warning := Config.GetTokenStorageWarning()",
                "Config.InitPath()",
            ]
        )
        self.assertEqual(config_read_check.scan_source("main.ahk", source), [])
        violations = config_read_check.scan_source(
            "lib/core/example.ahk", "locale := Config.ReadStartupLanguage()\n"
        )
        self.assertEqual(violations, [(1, "ReadStartupLanguage")])

    def test_flags_direct_ini_read(self) -> None:
        violations = config_read_check.scan_source(
            "lib/core/example.ahk", 'value := IniRead("Settings.ini", "Main", "Language", "")\n'
        )
        self.assertEqual(violations, [(1, "IniRead")])

    def test_scan_directory_finds_uppercase_extensions_and_reports_decode_failure(self) -> None:
        src = Path("virtual-src")
        files = [src / "nested" / "Uppercase.AHK", src / "broken.ahk"]

        def fake_read_text(self, encoding="utf-8", **kwargs):
            if self.name == "broken.ahk":
                raise UnicodeDecodeError("utf-8", b"\xff", 0, 1, "invalid start byte")
            return 'value := Config.GetImportant("x")\n'

        with (
            mock.patch.object(Path, "rglob", return_value=files),
            mock.patch.object(Path, "is_file", return_value=True),
            mock.patch.object(Path, "read_text", new=fake_read_text),
        ):
            violations = config_read_check.scan_directory(src)
        self.assertTrue(
            any("nested/Uppercase.AHK:1: Config.GetImportant" in item for item in violations)
        )
        self.assertTrue(
            any("broken.ahk: 无法按 UTF-8 解码" in item for item in violations)
        )

    def test_repository_has_no_unwhitelisted_legacy_reads(self) -> None:
        self.assertEqual(config_read_check.scan_directory(ROOT / "src"), [])


if __name__ == "__main__":
    unittest.main()
