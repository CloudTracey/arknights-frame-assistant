#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""AFA 旧配置读取入口静态边界检查。

运行时只能通过 SettingsService.GetCommitted() 查询已提交配置；配置存储
src/lib/base/config.ahk 内部读取文件、以及迁移期间登记的白名单文件例外。
普通源码出现 Config 的旧读取入口即失败。
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SRC = ROOT / "src"

CONFIG_STORAGE_PATH = "lib/base/config.ahk"
LEGACY_READ_WHITELIST = {
    "lib/core/settings/settings_service.ahk",
    "lib/ui/custom_key_editor.ahk",
    "lib/ui/gui.ahk",
    "lib/ui/key_bind.ahk",
}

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
    }
)
_LEGACY_READ_RE = re.compile(
    r"\bConfig\s*\.\s*("
    + "|".join(sorted(LEGACY_READ_MEMBERS, key=lambda name: (-len(name), name)))
    + r")\b",
    re.IGNORECASE,
)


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


def scan_source(rel_path: str, text: str) -> list[tuple[int, str]]:
    """返回源码中的旧配置读取入口 (行号, 成员名)。"""
    rel_path = rel_path.replace("\\", "/")
    while rel_path.startswith("./"):
        rel_path = rel_path[2:]
    exempt_paths = {path.casefold() for path in LEGACY_READ_WHITELIST | {CONFIG_STORAGE_PATH}}
    if rel_path.casefold() in exempt_paths:
        return []

    code = "\n".join(_strip_comments_and_strings(text))
    violations: list[tuple[int, str]] = []
    for match in _LEGACY_READ_RE.finditer(code):
        lineno = code.count("\n", 0, match.start()) + 1
        violations.append((lineno, match.group(1)))
    return violations


def scan_directory(src: Path) -> list[str]:
    """扫描源码树，返回稳定排序的违规字符串。"""
    violations: list[str] = []
    for path in sorted(src.rglob("*.ahk")):
        rel_path = path.relative_to(src).as_posix()
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            print(f"warning: skip non-UTF8 file {path.as_posix()}", file=sys.stderr)
            continue
        for lineno, member in scan_source(rel_path, text):
            violations.append(f"{rel_path}:{lineno}: Config.{member}")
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
        print("运行时请查询 SettingsService.GetCommitted()；迁移白名单登记在 tools/config_read_check.py")
        return 1

    print("PASS: config read boundary check passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
