#!/usr/bin/env python3
"""把 Everything 动作打成 Moni 可导入的 zip；zip 根必须直接是 action.json。

发行包含运行时文件与随包程序：清单、入口、setup、locales、bin、README。
tests/tools/.git/*.zip/*.sig 一律不进包；bin 下的 Everything.ini/db 是本机
试跑产物，打包时排除，避免把个人配置带给用户。
"""
import json
import pathlib
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MANIFEST = json.loads((ROOT / "action.json").read_text(encoding="utf-8"))
OUT = ROOT.parent / f"{MANIFEST['id']}-{MANIFEST['version']}.zip"

INCLUDE = ["action.json", "main.lua", "setup.lua", "locales", "bin", "icons", "README.md"]
SKIP_PARTS = {"__pycache__", ".git", "tests", "tools", "dist"}
SKIP_NAMES = {"everything.ini", "everything.db", "everything.db.tmp"}
SKIP_SUFFIXES = (".old-",)


def iter_files(path: pathlib.Path):
    if path.is_file():
        yield path
        return
    for child in sorted(path.rglob("*")):
        if not child.is_file():
            continue
        if SKIP_PARTS & set(child.relative_to(ROOT).parts):
            continue
        name = child.name.lower()
        if name in SKIP_NAMES or any(part in name for part in SKIP_SUFFIXES):
            continue
        yield child


def main() -> int:
    for name in INCLUDE:
        if not (ROOT / name).exists():
            print(f"missing {name}", file=sys.stderr)
            return 1
    for program in MANIFEST.get("programs", []):
        bundled = program.get("bundled")
        if bundled and not (ROOT / bundled).is_file():
            print(f"missing bundled executable {bundled}", file=sys.stderr)
            return 1
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for name in INCLUDE:
            for file in iter_files(ROOT / name):
                zf.write(file, file.relative_to(ROOT).as_posix())
    print(f"{OUT} {OUT.stat().st_size} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
