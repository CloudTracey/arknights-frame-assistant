#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""AFA 旧配置工作副本读写入口静态边界检查。

运行时只能通过 SettingsService.GetCommitted() 查询已提交配置；仅配置存储
src/lib/base/config.ahk 可以读取设置文件并解释其格式。普通源码出现旧读取入口、
旧工作副本引用/写入入口或直接调用 IniRead 即失败；main.ahk 的 ReadStartupLanguage
启动预读与设置协调边界初始化时的 LoadSettings 除外。
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SRC = ROOT / "src"

CONFIG_STORAGE_PATH = "lib/base/config.ahk"
LEGACY_READ_WHITELIST = set()

LEGACY_READ_MEMBERS = frozenset(
    {
        "GetHotkey",
        "GetImportant",
        "GetCustom",
        "AllHotkeys",
        "AllImportant",
        "AllCustom",
        "AllCustomHotkeys",
        "ReadHotkeyFromIni",
        "ReadImportantFromIni",
        "ReadCustomFromIni",
        "ReadCustomHotkeys",
        "LoadFromIni",
        "CustomHotkeyCount",
        "_HotkeySettings",
        "_ImportantSettings",
        "_CustomSettings",
        "_CustomHotkeySettings",
        "_IsLoaded",
    }
)
STARTUP_ONLY_READ_MEMBERS = frozenset({"ReadStartupLanguage"})
INITIAL_LOAD_MEMBERS = frozenset({"LoadSettings"})
SETTINGS_SERVICE_PATH = "lib/core/settings/settings_service.ahk"
LEGACY_WRITE_MEMBERS = frozenset(
    {
        "SetHotkey",
        "SetImportant",
        "SetCustom",
        "AddCustomHotkey",
        "RemoveCustomHotkeyAt",
        "SetCustomHotkeyField",
        "ResetHotkeyToDefaults",
        "SaveHotkeysToIni",
        "ReplaceWorkingCopy",
        "SaveToIni",
        "LoadDefaults",
    }
)
def _config_member_pattern(members: frozenset[str]) -> re.Pattern[str]:
    alternation = "|".join(sorted(members, key=lambda name: (-len(name), name)))
    return re.compile(r"\bConfig\s*\.\s*(" + alternation + r")\b", re.IGNORECASE)


_CONFIG_READ_RE = _config_member_pattern(LEGACY_READ_MEMBERS | STARTUP_ONLY_READ_MEMBERS)
_CONFIG_INITIAL_LOAD_RE = _config_member_pattern(INITIAL_LOAD_MEMBERS)
_CONFIG_WRITE_RE = _config_member_pattern(LEGACY_WRITE_MEMBERS)
_DIRECT_INI_READ_RE = re.compile(r"\bIniRead\s*\(", re.IGNORECASE)
_INITIALIZER_DECL_RE = re.compile(r"^    static\s+Initialize\s*\([^)]*\)\s*\{")


def _strip_comments_and_strings(text: str) -> list[str]:
    """去掉 AHK 注释与字符串字面量，保留每行位置以便报告行号。"""
    lines: list[str] = []
    quote = ""
    in_block_comment = False
    for raw in text.splitlines():
        if in_block_comment:
            if raw.rstrip().endswith("*/"):
                in_block_comment = False
            lines.append("")
            continue
        if not quote and raw.lstrip().startswith("/*"):
            in_block_comment = not raw.rstrip().endswith("*/")
            lines.append("")
            continue
        out: list[str] = []
        i = 0
        while i < len(raw):
            ch = raw[i]
            if quote:
                if ch == "`":
                    i += 2
                    continue
                if ch == quote:
                    quote = ""
                i += 1
                continue
            if ch in ('"', "'"):
                quote = ch
                out.append(" ")
                i += 1
                continue
            if ch == ";":
                break
            out.append(ch)
            i += 1
        lines.append("".join(out))
    return lines


def _is_inside_initialize(lines: list[str], lineno: int) -> bool:
    """判断 1-based 行号是否位于 SettingsService.Initialize() 方法体内。"""
    for start, line in enumerate(lines):
        if not _INITIALIZER_DECL_RE.match(line):
            continue
        depth = 0
        for end in range(start, len(lines)):
            depth += lines[end].count("{") - lines[end].count("}")
            if depth <= 0:
                return start < lineno <= end + 1
        return lineno > start
    return False


def _find_config_members(
    code: str, pattern: re.Pattern[str]
) -> list[tuple[int, str]]:
    return [
        (code.count("\n", 0, match.start()) + 1, match.group(1))
        for match in pattern.finditer(code)
    ]


def scan_source(rel_path: str, text: str) -> list[tuple[int, str]]:
    """返回源码中的旧配置读取入口 (行号, 成员名)。"""
    rel_path = rel_path.replace("\\", "/")
    while rel_path.startswith("./"):
        rel_path = rel_path[2:]
    exempt_paths = {path.casefold() for path in LEGACY_READ_WHITELIST | {CONFIG_STORAGE_PATH}}
    if rel_path.casefold() in exempt_paths:
        return []

    code_lines = _strip_comments_and_strings(text)
    code = "\n".join(code_lines)
    violations: list[tuple[int, str]] = []
    for lineno, member in _find_config_members(code, _CONFIG_READ_RE):
        if (rel_path.casefold() == "main.ahk"
            and member.casefold() == "readstartuplanguage"):
            continue
        violations.append((lineno, member))
    for lineno, member in _find_config_members(code, _CONFIG_INITIAL_LOAD_RE):
        if (rel_path.casefold() == SETTINGS_SERVICE_PATH
            and _is_inside_initialize(code_lines, lineno)):
            continue
        violations.append((lineno, member))
    violations.extend(_find_config_members(code, _CONFIG_WRITE_RE))
    for match in _DIRECT_INI_READ_RE.finditer(code):
        lineno = code.count("\n", 0, match.start()) + 1
        violations.append((lineno, "IniRead"))
    violations.sort()
    return violations


def scan_directory(src: Path) -> list[str]:
    """扫描源码树，返回稳定排序的违规字符串。"""
    violations: list[str] = []
    for path in sorted(
        path for path in src.rglob("*") if path.is_file() and path.suffix.casefold() == ".ahk"
    ):
        rel_path = path.relative_to(src).as_posix()
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            violations.append(f"{rel_path}: 无法按 UTF-8 解码，无法确认配置读取边界")
            continue
        for lineno, member in scan_source(rel_path, text):
            label = "IniRead" if member == "IniRead" else f"Config.{member}"
            violations.append(f"{rel_path}:{lineno}: {label}")
    return violations


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", default=str(DEFAULT_SRC), help="源码根目录（默认 src）")
    args = parser.parse_args(argv)

    src = Path(args.src)
    if not src.is_dir():
        print(f"error: source directory not found: {src}", file=sys.stderr)
        return 2

    violations = scan_directory(src)
    if violations:
        print(f"FAIL: config read boundary check found {len(violations)} violation(s)")
        for violation in violations:
            print("  " + violation)
        print("运行时请查询 SettingsService.GetCommitted()，窗口请使用 SettingsDraft；仅配置存储与启动/提交边界可访问设置文件")
        return 1

    print("PASS: config read boundary check passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
