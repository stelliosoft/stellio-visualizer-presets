#!/usr/bin/env python3
"""The agent skill (skill/stvis-preset/) as it is given away: the GitHub release (release.sh) and stellio's Studio bundle.

Into <out dir>: the skill's files and full.md, one text for a chat (SKILL.md, every reference, the example it starts
from); beside it <out dir>.zip, all of it under stvis-preset/ for an agent that works with files. With a stamp,
SKILL.md ends with it and the tool's address carries it (`npx` keeps what it fetched from an address for good).

Usage: pack_skill.py <out dir> [stamp]
"""
import pathlib
import shutil
import sys
import zipfile

ONE_TEXT_EXAMPLE = "glow"
TOOL = "https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz"

out = pathlib.Path(sys.argv[1])
stamp = sys.argv[2] if len(sys.argv) > 2 else ""
shutil.rmtree(out, ignore_errors=True)
shutil.copytree(pathlib.Path(__file__).resolve().parents[1] / "skill/stvis-preset", out,
                ignore=shutil.ignore_patterns(".DS_Store"))

for md in out.rglob("*.md"):
    text = md.read_text(encoding="utf-8")
    if stamp:
        text = text.replace(TOOL, f"{TOOL}?v={stamp}")
        if md.name == "SKILL.md":
            text = f"{text.rstrip()}\n\nVersion: {stamp}\n"
    md.write_text(text, encoding="utf-8")

files = sorted(p for p in out.rglob("*") if p.is_file())
with zipfile.ZipFile(out.with_name(out.name + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
    for p in files:
        info = zipfile.ZipInfo(f"stvis-preset/{p.relative_to(out).as_posix()}", (2026, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        z.writestr(info, p.read_bytes())

parts = [(out / "SKILL.md").read_text(encoding="utf-8")]
for p in files:
    name = p.relative_to(out).as_posix()
    if name.startswith("references/"):
        parts.append(f"# `{name}`\n\n{p.read_text(encoding='utf-8')}")
    elif name.startswith(f"examples/{ONE_TEXT_EXAMPLE}/"):
        parts.append(f"# `{name}`\n\n```\n{p.read_text(encoding='utf-8')}```\n")
(out / "full.md").write_text("\n---\n\n".join(parts), encoding="utf-8")
