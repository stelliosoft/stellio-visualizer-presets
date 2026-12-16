#!/usr/bin/env python3
"""
stvis-pack: Deterministic 5-step packager & headless verifier for Stellio .stvis (stvis/1) presets.

Usage:
  stvis_pack.py build <preset_src_dir> -o <out.stvis> [--verify] [--mp4 <out.mp4>] [--sheet <out.png>] [--frames 600]
  stvis_pack.py verify <preset.stvis> [--mp4 <out.mp4>] [--sheet <out.png>] [--frames 600]
"""

import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
MODULE_DIR = SCRIPT_DIR.parent.parent
PRELUDE_DIR = SCRIPT_DIR / "prelude"


def resolve_native_include() -> Path:
    candidates = [
        SCRIPT_DIR / "include",
        MODULE_DIR / "native" / "include",
    ]
    for c in candidates:
        if (c / "stvis_abi.h").is_file():
            return c
    return candidates[0]


NATIVE_INCLUDE = resolve_native_include()

CACHE_DIR = Path.home() / ".cache" / "stellio-stvis"
IS_WINDOWS = platform.system() == "Windows"
SOKOL_SHDC = CACHE_DIR / "bin" / ("sokol-shdc.exe" if IS_WINDOWS else "sokol-shdc")
WASM_CLANG = Path("/opt/homebrew/opt/emscripten/libexec/llvm/bin/clang")

# One sokol-tools-bin commit, never master: a new upload there would silently change every shader the pack emits.
SOKOL_SHDC_COMMIT = "4f5b2796806875dcf0a5a5dfa9f9dab462726a5e"
SOKOL_SHDC_BASE_URL = f"https://raw.githubusercontent.com/floooh/sokol-tools-bin/{SOKOL_SHDC_COMMIT}/bin"
SOKOL_SHDC_SHA256 = {
    "osx_arm64/sokol-shdc": "54b98765886f4abd3bb86ffcf8c75c5073073a7fb009e7f693fb2f4d9ce3baa6",
    "osx/sokol-shdc": "8d8b74e0f612f556a0f57ea5a49c1c64bf990eed518001db626332a9ef887afc",
    "linux_arm64/sokol-shdc": "da5e56ec9dc736b9fb7b43c881b2fe5616b2dd4beef7518dcfb5d60deb0eb50c",
    "linux/sokol-shdc": "2554534631a7c7c6c2261dc6d20a603cdabf0cc1390e293f5ca06d345bb48c13",
    "win32/sokol-shdc.exe": "10bd643a869cbacff606c28aa44f79a55ad545981c907889b6fb28bc8977b380",
}

# Backend outputs: (sokol-shdc language, bundle extension). Render shaders: .vert/.frag; compute: .comp.
# GLES render shaders stay GLSL ES 3.00 (run on GLES 3.0 phones); compute needs GLSL ES 3.10.
RENDER_LANGS = [("glsl300es", "gles300"), ("metal_macos", "msl"), ("glsl430", "gl430"), ("wgsl", "wgsl")]
COMPUTE_LANGS = [("glsl310es", "gles310"), ("metal_macos", "msl"), ("glsl430", "gl430"), ("wgsl", "wgsl")]
SHDC_SUFFIX = {"glsl300es": "glsl", "glsl310es": "glsl", "glsl430": "glsl", "metal_macos": "metal", "wgsl": "wgsl"}
KNOWN_REQUIRES = {"compute"}
MAX_GPU_ITEMS = 1048576

CANONICAL_TEX_SLOTS = {
    "u_audio_tex": 0,
    "u_cover_tex": 1,
    "u_lyrics_tex": 2,
    "u_asset_0": 3,
    "u_asset_1": 4,
    "u_asset_2": 5,
    "u_asset_3": 6,
    "u_pass_0": 7,
    "u_pass_1": 8,
    "u_pass_2": 9,
    "u_pass_3": 10,
}

VS_TEX_SLOTS = {"u_vpass_0": 0, "u_vpass_1": 1, "u_vpass_2": 2, "u_vpass_3": 3, "u_vpass_smp": 0}

DEFAULT_FULLSCREEN_VS = """
out vec2 v_uv;
void main() {
    vec2 p = vec2((gl_VertexIndex == 1) ? 3.0 : -1.0, (gl_VertexIndex == 2) ? 3.0 : -1.0);
    gl_Position = vec4(p, 0.0, 1.0);
    v_uv = p * 0.5 + 0.5;
}
"""

SLUG_RE = re.compile(r"^[a-z0-9_-]{1,64}$")


def fail(code: str, msg: str) -> None:
    print(f"ERROR [{code}]: {msg}", file=sys.stderr)
    sys.exit(1)


def find_headless_bin(explicit: str | None) -> Path:
    if explicit:
        p = Path(explicit)
        if p.is_file() and os.access(p, os.X_OK):
            return p
        fail("E_INTERNAL", f"stvis_headless not executable at {p}")
    exe_name = "stvis_headless.exe" if IS_WINDOWS else "stvis_headless"
    candidates = [
        CACHE_DIR / "host" / "bin" / exe_name,
        MODULE_DIR / "build" / "host" / "bin" / exe_name,
    ]
    which_bin = shutil.which(exe_name)
    if which_bin:
        candidates.append(Path(which_bin))
    for c in candidates:
        if c.is_file() and os.access(c, os.X_OK):
            return c
    # Build it automatically when running inside the stellio monorepo
    build_sh = MODULE_DIR / "scripts" / "build_stvis.sh"
    if build_sh.is_file():
        out_dir = CACHE_DIR / "host"
        subprocess.run([str(build_sh), "host", str(out_dir)], check=True)
        built = out_dir / "bin" / exe_name
        if built.is_file() and os.access(built, os.X_OK):
            return built
    fail(
        "E_INTERNAL",
        "stvis_headless binary not found (--verify is optional and requires a local stvis_headless build). "
        "Omit --verify to build a ready-to-load .stvis bundle, and preview it live in the Stellio Browser Studio via Watch .stvis.",
    )


def _sokol_shdc_platform_path() -> str:
    sys_name = platform.system()
    machine = platform.machine().lower()
    is_arm64 = machine in ("arm64", "aarch64")
    is_x64 = machine in ("x86_64", "amd64", "x64")

    if sys_name == "Darwin":
        if is_arm64:
            return "osx_arm64/sokol-shdc"
        if is_x64:
            return "osx/sokol-shdc"
    elif sys_name == "Linux":
        if is_arm64:
            return "linux_arm64/sokol-shdc"
        if is_x64:
            return "linux/sokol-shdc"
    elif sys_name == "Windows":
        if is_x64:
            return "win32/sokol-shdc.exe"

    fail("E_INTERNAL", f"Unsupported platform for automatic sokol-shdc download: {sys_name} ({machine})")
    return ""


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def ensure_shdc() -> Path:
    rel = _sokol_shdc_platform_path()
    want = SOKOL_SHDC_SHA256[rel]
    # a cached binary from another commit (an older master download) is replaced
    if SOKOL_SHDC.is_file() and (IS_WINDOWS or os.access(SOKOL_SHDC, os.X_OK)) and _sha256(SOKOL_SHDC.read_bytes()) == want:
        return SOKOL_SHDC

    url = f"{SOKOL_SHDC_BASE_URL}/{rel}"
    SOKOL_SHDC.parent.mkdir(parents=True, exist_ok=True)
    print(f"Downloading sokol-shdc to {SOKOL_SHDC}...", file=sys.stderr)
    tmp_fd, tmp_name = tempfile.mkstemp(prefix="sokol-shdc-", dir=str(SOKOL_SHDC.parent))
    tmp_path = Path(tmp_name)
    try:
        os.close(tmp_fd)
        with urllib.request.urlopen(url, timeout=60) as resp:
            data = resp.read()
        if _sha256(data) != want:
            fail("E_INTERNAL", f"sokol-shdc from {url} does not match its pinned SHA-256")
        tmp_path.write_bytes(data)
        if not IS_WINDOWS:
            tmp_path.chmod(tmp_path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
        os.replace(tmp_path, SOKOL_SHDC)
    except SystemExit:
        tmp_path.unlink(missing_ok=True)
        raise
    except Exception as ex:
        tmp_path.unlink(missing_ok=True)
        fail("E_INTERNAL", f"Failed to download sokol-shdc from {url}: {ex}")

    if not SOKOL_SHDC.is_file():
        fail("E_INTERNAL", f"sokol-shdc not found at {SOKOL_SHDC}")
    return SOKOL_SHDC


def validate_manifest(src_dir: Path) -> dict:
    mpath = src_dir / "manifest.json"
    if not mpath.is_file():
        fail("E_MANIFEST_SCHEMA", f"Missing {mpath}")
    try:
        m = json.loads(mpath.read_text(encoding="utf-8"))
    except Exception as ex:
        fail("E_MANIFEST_SCHEMA", f"Invalid JSON in manifest.json: {ex}")

    if not isinstance(m, dict):
        fail("E_MANIFEST_SCHEMA", "manifest.json root must be an object")

    fmt = m.get("format")
    if fmt != "stvis/1":
        fail("E_FORMAT_VERSION", f"Unsupported format '{fmt}' (expected 'stvis/1')")

    pid = m.get("id", "")
    if not isinstance(pid, str) or not SLUG_RE.match(pid):
        fail("E_MANIFEST_SCHEMA", f"Invalid preset id '{pid}'")

    for req in ("name", "author", "version"):
        if not isinstance(m.get(req), str) or not m[req]:
            fail("E_MANIFEST_SCHEMA", f"Missing required string field '{req}'")

    if not isinstance(m.get("inputs"), list):
        fail("E_MANIFEST_SCHEMA", "Missing required array 'inputs'")

    wasm_cfg = m.get("wasm")
    if wasm_cfg is not None:
        if not isinstance(wasm_cfg, dict):
            fail("E_MANIFEST_SCHEMA", "'wasm' must be an object")
        wpath = wasm_cfg.get("path", "update.wasm")
        if not isinstance(wpath, str) or not wpath or wpath.startswith("/") or ".." in wpath or "\\" in wpath:
            fail("E_MANIFEST_SCHEMA", f"Unsafe wasm path '{wpath}'")

    assets = m.get("assets", [])
    if len(assets) > 4:
        fail("E_MANIFEST_SCHEMA", "Maximum 4 assets allowed")
    seen_slots = set()
    for a in assets:
        slot = a.get("slot")
        if not isinstance(slot, int) or slot < 0 or slot > 3 or slot in seen_slots:
            fail("E_MANIFEST_SCHEMA", f"Invalid or duplicate asset slot {slot}")
        seen_slots.add(slot)
        ap = a.get("path", "")
        if not ap.startswith("assets/") or ".." in ap:
            fail("E_MANIFEST_SCHEMA", f"Invalid asset path '{ap}'")
        if not (src_dir / ap).is_file():
            fail("E_MANIFEST_SCHEMA", f"Asset file not found: {ap}")

    targets = m.get("targets", {})
    if len(targets) > 16:
        fail("E_MANIFEST_SCHEMA", "Maximum 16 targets allowed")

    requires = m.get("requires", [])
    if not isinstance(requires, list) or any(r not in KNOWN_REQUIRES for r in requires):
        fail("E_MANIFEST_SCHEMA", f"'requires' must list only {sorted(KNOWN_REQUIRES)}")

    buffers = m.get("buffers", {})
    if not isinstance(buffers, dict) or len(buffers) > 8:
        fail("E_MANIFEST_SCHEMA", "'buffers' must be an object of up to 8 buffers")
    for bname, b in buffers.items():
        if not SLUG_RE.match(bname) or not isinstance(b, dict):
            fail("E_MANIFEST_SCHEMA", f"Invalid buffer '{bname}'")
        if not isinstance(b.get("count"), int) or not 1 <= b["count"] <= MAX_GPU_ITEMS or b.get("stride") not in (16, 32, 48, 64):
            fail("E_MANIFEST_SCHEMA", f"Buffer '{bname}' needs 'count' 1..{MAX_GPU_ITEMS} and 'stride' 16, 32, 48 or 64")

    passes = m.get("passes", [])
    if not isinstance(passes, list) or len(passes) == 0 or len(passes) > 16:
        fail("E_MANIFEST_SCHEMA", "'passes' must contain 1..16 passes")
    if "compute" in passes[-1] or passes[-1].get("target") != "screen":
        fail("E_MANIFEST_SCHEMA", "Final pass must target 'screen'")
    uses_compute = bool(buffers) or any("compute" in p for p in passes)
    if uses_compute and "compute" not in requires:
        fail("E_MANIFEST_SCHEMA", 'Compute passes and buffers need "requires": ["compute"]')

    # Check DAG acyclicity on non-:prev edges
    adj: dict[str, set[str]] = {t: set() for t in targets}
    for p in passes:
        if "compute" in p:
            if not isinstance(p["compute"], str) or not SLUG_RE.match(p["compute"]):
                fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' has invalid compute shader name")
            if not isinstance(p.get("threads"), int) or not 1 <= p["threads"] <= MAX_GPU_ITEMS:
                fail("E_MANIFEST_SCHEMA", f"Compute pass '{p.get('id')}' needs 'threads' 1..{MAX_GPU_ITEMS}")
            for b in p.get("buffers", []):
                if b not in buffers:
                    fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' binds unknown buffer '{b}'")
                if p["threads"] > buffers[b].get("count", 0):
                    fail("E_MANIFEST_SCHEMA",
                         f"Compute pass '{p.get('id')}' runs {p['threads']} threads over buffer '{b}' of {buffers[b].get('count')}")
            continue
        ib = p.get("instance_buffer")
        if ib is not None and ib not in buffers:
            fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' instance_buffer names no buffer")
        shd_name = p.get("shader", "")
        if not isinstance(shd_name, str) or not SLUG_RE.match(shd_name):
            fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' has invalid shader name '{shd_name}'")
        tgt = p.get("target")
        if tgt != "screen" and tgt not in targets:
            fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' references unknown target '{tgt}'")
        if p.get("depth_test") and (tgt == "screen" or not targets[tgt].get("depth")):
            fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' uses depth_test without depth:true target")
        for r in p.get("reads", []):
            if r in ("audio", "cover", "lyrics") or r.startswith("asset:"):
                continue
            is_prev = r.endswith(":prev")
            tname = r[:-5] if is_prev else r
            if tname not in targets:
                fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' reads unknown target '{tname}'")
            if is_prev and not targets[tname].get("feedback"):
                fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' reads '{r}' but target has feedback:false")
            if not is_prev and tgt != "screen":
                if tname == tgt:
                    fail("E_MANIFEST_SCHEMA", f"Pass '{p.get('id')}' reads and writes '{tgt}' without :prev")
                adj[tname].add(tgt)

    color = {t: 0 for t in targets}

    def dfs(u: str) -> bool:
        color[u] = 1
        for v in adj[u]:
            if color[v] == 1 or (color[v] == 0 and dfs(v)):
                return True
        color[u] = 2
        return False

    for t in targets:
        if color[t] == 0 and dfs(t):
            fail("E_MANIFEST_SCHEMA", "Cycle detected in render pass DAG")

    return m


def compile_wasm(src_dir: Path, manifest: dict, out_wasm: Path) -> None:
    wasm_cfg = manifest.get("wasm")
    if not wasm_cfg:
        return
    wpath = wasm_cfg.get("path", "update.wasm")
    if not isinstance(wpath, str) or not wpath or wpath.startswith("/") or ".." in wpath or "\\" in wpath:
        fail("E_MANIFEST_SCHEMA", f"Unsafe wasm path '{wpath}'")
    c_src = src_dir / "update.c"
    prebuilt = src_dir / wpath
    if c_src.is_file():
        if WASM_CLANG.is_file():
            clang = WASM_CLANG
        else:
            found_clang = shutil.which("clang")
            if not found_clang:
                fail("E_WASM_ABI", "clang (with wasm32 target support) is required to compile update.c")
            clang = Path(found_clang)
        cmd = [
            str(clang),
            "--target=wasm32",
            "-O3",
            "-nostdlib",
            f"-I{NATIVE_INCLUDE}",
            "-Wl,--no-entry",
            "-Wl,--export=stvis_get_context_ptr",
            "-Wl,--export=stvis_init",
            "-Wl,--export=stvis_update",
            "-o",
            str(out_wasm),
            str(c_src),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0:
            fail("E_WASM_ABI", f"wasm32 compile failed:\n{res.stderr}")
    elif prebuilt.is_file():
        shutil.copy2(prebuilt, out_wasm)
    else:
        fail("E_WASM_ABI", f"Manifest declares wasm '{wasm_cfg.get('path')}' but neither update.c nor prebuilt wasm exists")


def normalize_msl_slots(msl_code: str, slots: dict) -> str:
    """
    SPIRV-Cross compacts MSL [[texture(n)]] and [[sampler(n)]] sequentially starting from 0.
    Rewrite both texture2d<...> <name> [[texture(m)]] and sampler <name>_smp [[sampler(m)]]
    to canonical slots (fragment and compute: 0..10; vertex: u_vpass_0..3 -> 0..3, u_vpass_smp -> 0) so
    stvis_core binds deterministically with zero reflection JSON.
    """
    def repl_tex(match: re.Match) -> str:
        prefix, name = match.group(1), match.group(2)
        slot = slots.get(name)
        return f"{prefix}{name} [[texture({slot})]]" if slot is not None else match.group(0)

    def repl_smp(match: re.Match) -> str:
        prefix, name = match.group(1), match.group(2)
        slot = slots.get(name, slots.get(name[:-4] if name.endswith("_smp") else name))
        return f"{prefix}{name} [[sampler({slot})]]" if slot is not None else match.group(0)

    out = re.sub(r"(texture2d<[^>]+>\s+)(\w+)\s+\[\[texture\((\d+)\)\]\]", repl_tex, msl_code)
    out = re.sub(r"(sampler\s+)(\w+)\s+\[\[sampler\((\d+)\)\]\]", repl_smp, out)
    return out


def stage_prelude(stage: str) -> str:
    common = (PRELUDE_DIR / "stvis_prelude.common.glsl").read_text(encoding="utf-8")
    text = (PRELUDE_DIR / f"stvis_prelude.{stage}.glsl").read_text(encoding="utf-8")
    return text.replace("// @stvis_common", common)


def run_shdc(shdc: Path, src: str, name: str, langs: list, tmp_path: Path) -> None:
    in_glsl = tmp_path / f"{name}.glsl"
    in_glsl.write_text(src, encoding="utf-8")
    res = subprocess.run(
        [str(shdc), "-i", str(in_glsl), "-o", str(tmp_path / name), "-l", ":".join(l for l, _ in langs), "-f", "bare"],
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        fail("E_SHADER_COMPILE", f"sokol-shdc failed for '{name}':\n{res.stderr}\n{res.stdout}")


def compile_shaders(src_dir: Path, manifest: dict, out_shaders_dir: Path) -> None:
    shdc = ensure_shdc()
    out_shaders_dir.mkdir(parents=True, exist_ok=True)
    preludes = {stage: stage_prelude(stage) for stage in ("vert", "frag", "comp")}

    with tempfile.TemporaryDirectory(prefix="stvis_shdc_") as tmp:
        tmp_path = Path(tmp)
        for shd in sorted({p["shader"] for p in manifest["passes"] if "compute" not in p}):
            fs_src_path = src_dir / "shaders" / f"{shd}.frag.glsl"
            if not fs_src_path.is_file():
                # Also allow <shd>.glsl shorthand for fragment-only presets
                alt = src_dir / "shaders" / f"{shd}.glsl"
                if alt.is_file():
                    fs_src_path = alt
                else:
                    fail("E_SHADER_COMPILE", f"Missing fragment shader shaders/{shd}.frag.glsl")
            vs_src_path = src_dir / "shaders" / f"{shd}.vert.glsl"
            vs_body = vs_src_path.read_text(encoding="utf-8") if vs_src_path.is_file() else DEFAULT_FULLSCREEN_VS
            fs_body = fs_src_path.read_text(encoding="utf-8")
            combined = (
                f"@vs vs\n{preludes['vert']}\n{vs_body}\n@end\n\n"
                f"@fs fs\n{preludes['frag']}\n{fs_body}\n@end\n\n@program prog vs fs\n"
            )
            run_shdc(shdc, combined, shd, RENDER_LANGS, tmp_path)
            for lang, ext in RENDER_LANGS:
                suffix = SHDC_SUFFIX[lang]
                for stage, out_stage in (("vertex", "vert"), ("fragment", "frag")):
                    code = (tmp_path / f"{shd}_prog_{lang}_{stage}.{suffix}").read_text(encoding="utf-8")
                    if lang == "metal_macos":
                        code = normalize_msl_slots(code, VS_TEX_SLOTS if stage == "vertex" else CANONICAL_TEX_SLOTS)
                    (out_shaders_dir / f"{shd}.{ext}.{out_stage}").write_text(code, encoding="utf-8")

        for shd in sorted({p["compute"] for p in manifest["passes"] if "compute" in p}):
            cs_src_path = src_dir / "shaders" / f"{shd}.comp.glsl"
            if not cs_src_path.is_file():
                fail("E_SHADER_COMPILE", f"Missing compute shader shaders/{shd}.comp.glsl")
            combined = f"@cs cs\n{preludes['comp']}\n{cs_src_path.read_text(encoding='utf-8')}\n@end\n\n@program prog cs\n"
            run_shdc(shdc, combined, shd, COMPUTE_LANGS, tmp_path)
            for lang, ext in COMPUTE_LANGS:
                code = (tmp_path / f"{shd}_prog_{lang}_compute.{SHDC_SUFFIX[lang]}").read_text(encoding="utf-8")
                if lang == "metal_macos":
                    code = normalize_msl_slots(code, CANONICAL_TEX_SLOTS)
                (out_shaders_dir / f"{shd}.{ext}.comp").write_text(code, encoding="utf-8")


def write_deterministic_zip(stage_dir: Path, out_zip: Path) -> None:
    out_zip.parent.mkdir(parents=True, exist_ok=True)
    files = sorted(p for p in stage_dir.rglob("*") if p.is_file())
    with zipfile.ZipFile(out_zip, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for f in files:
            rel = f.relative_to(stage_dir).as_posix()
            zi = zipfile.ZipInfo(rel, date_time=(2026, 1, 1, 0, 0, 0))
            zi.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(zi, f.read_bytes())


def run_verify(stvis_path: Path, headless: Path, frames: int, width: int, height: int,
               preview_out: Path | None, sheet_out: Path | None, mp4_out: Path | None) -> None:
    cmd = [
        str(headless),
        str(stvis_path),
        "--frames", str(frames),
        "--width", str(width),
        "--height", str(height),
    ]
    if preview_out:
        cmd += ["--preview", str(preview_out)]
    if sheet_out:
        cmd += ["--sheet", str(sheet_out)]
    if mp4_out:
        cmd += ["--mp4", str(mp4_out)]
    res = subprocess.run(cmd, text=True)
    if res.returncode != 0:
        sys.exit(res.returncode)


def cmd_build(args: argparse.Namespace) -> None:
    src_dir = Path(args.src_dir).resolve()
    manifest = validate_manifest(src_dir)
    out_zip = Path(args.output).resolve() if args.output else Path(f"{manifest['id']}.stvis").resolve()

    with tempfile.TemporaryDirectory(prefix="stvis_stage_") as stage:
        stage_dir = Path(stage)
        shutil.copy2(src_dir / "manifest.json", stage_dir / "manifest.json")

        # Assets
        for a in manifest.get("assets", []):
            dst = stage_dir / a["path"]
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src_dir / a["path"], dst)

        # Optional WASM
        if manifest.get("wasm"):
            wasm_dst = stage_dir / manifest["wasm"].get("path", "update.wasm")
            wasm_dst.parent.mkdir(parents=True, exist_ok=True)
            compile_wasm(src_dir, manifest, wasm_dst)

        # Shaders
        compile_shaders(src_dir, manifest, stage_dir / "shaders")

        # Write archive (pre-verify)
        write_deterministic_zip(stage_dir, out_zip)

        # Optional headless 600-frame verify + preview.webp
        if args.verify:
            headless = find_headless_bin(args.headless)
            preview_path = stage_dir / "preview.webp"
            run_verify(
                out_zip,
                headless,
                frames=args.frames,
                width=args.width,
                height=args.height,
                preview_out=preview_path,
                sheet_out=Path(args.sheet).resolve() if args.sheet else None,
                mp4_out=Path(args.mp4).resolve() if args.mp4 else None,
            )
            if preview_path.is_file():
                write_deterministic_zip(stage_dir, out_zip)

    print(f"Packed {out_zip} ({out_zip.stat().st_size} bytes)")


def cmd_verify(args: argparse.Namespace) -> None:
    stvis_path = Path(args.stvis_file).resolve()
    headless = find_headless_bin(args.headless)
    run_verify(
        stvis_path,
        headless,
        frames=args.frames,
        width=args.width,
        height=args.height,
        preview_out=Path(args.preview).resolve() if args.preview else None,
        sheet_out=Path(args.sheet).resolve() if args.sheet else None,
        mp4_out=Path(args.mp4).resolve() if args.mp4 else None,
    )


def main() -> None:
    ap = argparse.ArgumentParser(prog="stvis-pack", description="Stellio .stvis preset packager & verifier")
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="Build a .stvis bundle from source directory")
    b.add_argument("src_dir", help="Preset source directory")
    b.add_argument("-o", "--output", help="Output .stvis path")
    b.add_argument("--verify", action="store_true", help="Run headless verification and embed preview.webp")
    b.add_argument("--frames", type=int, default=600)
    b.add_argument("--width", type=int, default=540)
    b.add_argument("--height", type=int, default=960)
    b.add_argument("--sheet", help="Optional 4-frame contact sheet PNG path")
    b.add_argument("--mp4", help="Optional 60fps MP4 output path")
    b.add_argument("--headless", help="Explicit path to stvis_headless binary")
    b.set_defaults(func=cmd_build)

    v = sub.add_parser("verify", help="Verify an existing .stvis bundle headlessly")
    v.add_argument("stvis_file", help="Path to .stvis bundle")
    v.add_argument("--frames", type=int, default=600)
    v.add_argument("--width", type=int, default=540)
    v.add_argument("--height", type=int, default=960)
    v.add_argument("--preview", help="Optional preview.webp output path")
    v.add_argument("--sheet", help="Optional 4-frame contact sheet PNG path")
    v.add_argument("--mp4", help="Optional 60fps MP4 output path")
    v.add_argument("--headless", help="Explicit path to stvis_headless binary")
    v.set_defaults(func=cmd_verify)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
