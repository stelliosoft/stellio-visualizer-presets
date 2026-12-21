#!/usr/bin/env node
// stvis-pack: packs a preset folder into a .stvis (the same packer as the Browser Studio) and verifies one headlessly.
//   stvis-pack live <preset_dir> [--port N]   (live.mjs: the Studio in a browser, showing each save)
//   stvis-pack build <preset_dir> [-o out.stvis] [--verify [--frames 600] [--width 540] [--height 960]
//                    [--sheet out.png] [--mp4 out.mp4] [--headless path]]
//   stvis-pack preview <preset_dir | preset.stvis> [-o prefix] ...   (preview.mjs: stills, what moved, what the music does)
//   stvis-pack verify <preset.stvis> [--preview out.webp] [--sheet out.png] [--mp4 out.mp4] [--frames 600] ...
//   stvis-pack share <preset_dir | preset.stvis> [--title T] [--author A]   (share.mjs: a stellio.ru link, 14 days)
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { PackError, formatDiagnostic, zipStage } from './packer.mjs';
import { unzipSync } from './fflate.mjs';
import { nodePacker, readTree } from './node.mjs';
import { step } from './progress.mjs';

const USAGE = `usage:
  stvis-pack live <preset_dir> [--port N]
                   the Browser Studio at a local address, showing the preset after each save; errors are printed here
  stvis-pack build <preset_dir> [-o out.stvis] [--verify] [--frames N] [--width W] [--height H]
                   [--sheet out.png] [--mp4 out.mp4] [--headless path/to/stvis_headless]
  stvis-pack preview <preset_dir | preset.stvis> [-o prefix]
                   packs, plays 10 s of music, a pause and a new track; prints what the picture does and writes
                   <prefix>_sheet.png (stills, pause and resume, what moved, the spectrum); --clip: also <prefix>_clip.mp4 with sound
                   --fast: a draft to iterate on, 30 fps at 288x512, the stills and the pause, no beat, jump or cost findings
                   only some moments, 0 to 31.5 s (a pause at 10, play at 12.5, another track at 13.5, the first again at 23.5; --pause SEC holds the pause that long (2.5) and moves the rest by as much; --play SEC plays that long before the new track (1), for a whole resume): --at 3.2,4.5 (up to 4: each whole too, for a detail) | --from 3 --to 4 --frames 12
                   the whole song, start to end at its real length: --song (8 stills) | --song --at 60,170
                   against a video of the look to match: --reference <video> (its sound, its frames beside the preset's at
                     the same seconds; 8 over it, or --at)
                   conditions: --audio <file | part of a Studio track's title> --start SEC
                   --lyrics <words | lines | none | file.lrc> --track title=...,artist=...,album=...,genre=...,
                     number=3,count=12,albumTrack=3,year=2024,length=215
                   --cover <file | color | dark | light | none> --set param=value (repeat) --tier 0..3
                   --over <dark | light | none> (a transparent preset's screen) --reduce-motion --width W --height H
  stvis-pack verify <preset.stvis> [--preview out.webp] [--sheet out.png] [--mp4 out.mp4] [--frames N]
                    [--width W] [--height H] [--headless path]
  stvis-pack share <preset_dir | preset.stvis> [--title T] [--author A]
                   packs if needed and publishes it on stellio.ru, as the Studio's Publish does; prints the link
                   (anyone opens it, Stellio imports it) and when it expires. Title and author: the manifest's by default`;

function parseArgs(argv) {
  const opts = { _: [], frames: argv[0] === 'preview' ? 8 : 600, width: 540, height: 960 };
  const valued = { '-o': 'output', '--output': 'output', '--frames': 'frames', '--width': 'width', '--height': 'height',
    '--sheet': 'sheet', '--mp4': 'mp4', '--headless': 'headless', '--preview': 'preview', '--audio': 'audio', '--start': 'start', '--cover': 'cover', '--lyrics': 'lyrics',
    '--engine': 'engine', '--port': 'port',
    '--at': 'at', '--from': 'from', '--to': 'to', '--tier': 'tier', '--over': 'over', '--pause': 'pause', '--play': 'play',
    '--title': 'title', '--author': 'author', '--reference': 'reference' };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a in valued) {
      if (i + 1 >= argv.length) usage(`${a} needs a value`);
      if (a === '--width' || a === '--height') opts.sized = true;
      opts[valued[a]] = ['frames', 'width', 'height', 'tier', 'port'].includes(valued[a]) ? parseInt(argv[++i], 10) : ['pause', 'play'].includes(valued[a]) ? +argv[++i] : argv[++i];
    } else if (a === '--track') opts.track = trackOf(argv[++i] ?? '');
    else if (a === '--set') (opts.set ??= []).push(argv[++i] ?? usage('--set needs param=value'));
    else if (a === '--clip' || a === '--song' || a === '--fast') opts[a.slice(2)] = true;
    else if (a === '--reduce-motion') opts.reduceMotion = true;
    else if (a === '--verify') opts.verify = true;
    else if (a === '-h' || a === '--help') usage();
    else if (a.startsWith('-')) usage(`unknown option ${a}`);
    else opts._.push(a);
  }
  return opts;
}

/** title=...,number=3 as an object; a comma inside a value stays in it. */
function trackOf(s) {
  const texts = ['title', 'artist', 'album', 'genre'], numbers = ['number', 'count', 'albumTrack', 'year', 'length'], out = {};
  for (const part of s.split(new RegExp(`,\\s*(?=(?:${[...texts, ...numbers].join('|')})=)`))) {
    const [, key, value] = /^(\w+)=(.*)$/s.exec(part) ?? [], number = numbers.includes(key);
    if (!(number ? value && +value >= 0 : texts.includes(key))) usage(`--track ${part}: ${texts.join('=, ')}= take a text, ${numbers.join('=, ')}= a number`);
    out[key] = number ? +value : value;
  }
  return out;
}

function usage(err) {
  if (err) console.error(`stvis-pack: ${err}`);
  if (!err) console.error(USAGE);
  else console.error('npx stvis-pack --help lists the commands');
  process.exit(err ? 2 : 0);
}

function findHeadless(explicit) {
  const exe = process.platform === 'win32' ? 'stvis_headless.exe' : 'stvis_headless';
  const candidates = explicit ? [explicit] : [path.join(os.homedir(), '.cache', 'stellio-stvis', 'host', 'bin', exe),
    ...(process.env.PATH ?? '').split(path.delimiter).map(d => path.join(d, exe))];
  for (const c of candidates) {
    try { fs.accessSync(c, fs.constants.X_OK); if (fs.statSync(c).isFile()) return c; } catch { /* next */ }
  }
  console.error(`ERROR [E_INTERNAL]: stvis_headless not found${explicit ? ` at ${explicit}` : ''} (--verify needs a local stvis_headless build; `
    + 'omit it and preview the .stvis in the Browser Studio)');
  process.exit(1);
}

/**
 * Every WGSL stage of a bundle compiled by WebGPU itself (Dawn's Tint, as in Chrome; the optional `webgpu` package):
 * the Studio's E_SHADER_COMPILE caught at pack time. A reserved word names the GLSL line that holds it.
 */
async function wgslDiagnostics(entries) {
  let webgpu;
  try {
    webgpu = await import('webgpu');
  } catch {
    console.error('warning: WGSL not checked: the optional webgpu package is missing (npm install)');
    return [];
  }
  Object.assign(globalThis, webgpu.globals);
  const gpu = webgpu.create([]); // referenced until the device is destroyed: Dawn crashes once it is collected
  const device = await (await gpu.requestAdapter()).requestDevice();
  device.addEventListener('uncapturederror', e => e.preventDefault());
  const dec = new TextDecoder(), diags = [];
  const sources = Object.entries(entries).filter(([p]) => p.startsWith('src/') && p.endsWith('.glsl'));
  for (const [p, code] of Object.entries(entries).filter(([q]) => /\.wgsl\.(vert|frag|comp)$/.test(q))) {
    const info = await device.createShaderModule({ code: dec.decode(code) }).getCompilationInfo();
    for (const m of info.messages.filter(x => x.type === 'error')) {
      const word = /'(\w+)' is a reserved keyword/.exec(m.message)?.[1];
      const at = word && sources.flatMap(([f, b]) => dec.decode(b).split('\n').flatMap((ln, i) =>
        (new RegExp(`\\b${word}\\b`).test(ln) ? [{ file: f.slice(4), line: i + 1 }] : [])))[0];
      diags.push(at
        ? { ...at, col: 0, severity: 'error', code: 'E_SHADER_COMPILE', message: `'${word}' is a WGSL (WebGPU) reserved word: rename it` }
        : { file: p, line: m.lineNum, col: m.linePos, severity: 'error', code: 'E_SHADER_COMPILE', message: `${m.message} (WGSL, the WebGPU translation)` });
    }
  }
  device.destroy();
  return diags;
}

async function runVerify(stvis, o, preview) {
  const wgsl = await wgslDiagnostics(unzipSync(new Uint8Array(fs.readFileSync(stvis))));
  if (wgsl.length) {
    printFailure({ code: 'E_SHADER_COMPILE', diagnostics: wgsl }, ' (WebGPU)');
    process.exit(1);
  }
  const args = [stvis, '--frames', String(o.frames), '--width', String(o.width), '--height', String(o.height)];
  if (preview) args.push('--preview', preview);
  if (o.sheet) args.push('--sheet', path.resolve(o.sheet));
  if (o.mp4) args.push('--mp4', path.resolve(o.mp4));
  const end = step(`verifying ${path.basename(stvis)} in stvis_headless`, { limit: 660e3, why: 'stvis_headless hangs: fewer --frames, or a loop that never ends in update.c or a shader' });
  const r = spawnSync(findHeadless(o.headless), args, { stdio: 'inherit', timeout: 600e3 });
  end();
  if (r.error?.code === 'ETIMEDOUT') console.error('ERROR [E_TIMEOUT] stvis_headless did not finish in 10 min: fewer --frames, or a loop that never ends in update.c or a shader');
  if (r.status !== 0) process.exit(r.status ?? 1);
}

function printFailure(e, suffix = '') {
  console.error(`ERROR [${e.code}]${suffix}`);
  for (const d of e.diagnostics) console.error(formatDiagnostic(d));
}

function presetDir(o) {
  const dir = path.resolve(o._[1] ?? usage(`${o._[0]} needs a preset folder`));
  if (!fs.existsSync(path.join(dir, 'manifest.json'))) usage(`${dir} has no manifest.json`);
  return dir;
}

async function build(o) {
  const srcDir = presetDir(o);
  const packer = await nodePacker();
  const t0 = performance.now(), end = step(`packing ${path.basename(srcDir)}`);
  let r;
  try {
    r = await packer.pack(readTree(srcDir));
    end();
  } catch (e) {
    if (!(e instanceof PackError)) throw e;
    printFailure(e);
    process.exit(1);
  }
  for (const d of r.warnings) console.error(formatDiagnostic(d));
  const out = path.resolve(o.output ?? `${r.manifest.id}.stvis`);
  fs.mkdirSync(path.dirname(out), { recursive: true });
  let zip = r.zip;
  fs.writeFileSync(out, zip);
  if (o.verify) {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_verify_'));
    const preview = path.join(tmp, 'preview.webp');
    await runVerify(out, o, preview);
    if (fs.existsSync(preview) && !r.stage['preview.webp']) {
      zip = zipStage({ ...r.stage, 'preview.webp': new Uint8Array(fs.readFileSync(preview)) });
      fs.writeFileSync(out, zip);
    }
    fs.rmSync(tmp, { recursive: true, force: true });
  }
  console.log(`Packed ${out} (${zip.length} bytes) in ${Math.round(performance.now() - t0)} ms`);
  return { zip, manifest: r.manifest };
}

/** Each build's outcome goes to this terminal and to the page. */
async function runLive(o) {
  const dir = presetDir(o), packer = await nodePacker(), { live } = await import('./live.mjs');
  const url = await live(dir, o.port || 0, async () => {
    const t0 = performance.now();
    try {
      const { zip, warnings } = await packer.pack(readTree(dir));
      for (const d of warnings) console.log(formatDiagnostic(d));
      console.log(`ok, ${zip.length} bytes in ${Math.round(performance.now() - t0)} ms`);
      return { zip };
    } catch (e) {
      const diagnostics = e.diagnostics ?? [{ file: '', line: 0, col: 0, severity: 'error', message: e.message }];
      printFailure({ code: e.code ?? 'E_INTERNAL', diagnostics });
      return { error: { code: e.code ?? 'E_INTERNAL', message: formatDiagnostic(diagnostics.find(d => d.severity === 'error') ?? diagnostics[0]) } };
    }
  });
  console.log(`Open ${url} in Chrome, Edge or Safari: it shows ${path.basename(dir)} after each save. Ctrl+C ends it.`);
}

async function runPreview(o) {
  const src = path.resolve(o._[1] ?? usage('preview needs a preset folder or a .stvis file'));
  const isDir = fs.statSync(src, { throwIfNoEntry: false })?.isDirectory(), name = path.basename(src).replace(/\.stvis$/, '');
  for (const [k, min, max] of [['width', 16, 4096], ['height', 16, 4096], ['frames', 1, 64], ['tier', 0, 3], ['start', 0, 1e5], ['pause', 0.5, 15], ['play', 0.5, 15]]) {
    if (o[k] !== undefined && !(+o[k] >= min && +o[k] <= max)) usage(`--${k}: a number from ${min} to ${max}`);
  }
  const inside = p => { const r = path.relative(src, p); return isDir && !r.startsWith('..') && !r.startsWith('.stvis') && !path.isAbsolute(r); };
  if (o.output && inside(path.resolve(o.output))) usage('-o is inside the preset, which packs every picture in it: choose another folder');
  const out = path.resolve(o.output ?? (inside(path.resolve(name)) ? path.join(src, '.stvis', name) : name)), stvis = isDir ? `${out}.stvis` : src;
  fs.mkdirSync(path.dirname(out), { recursive: true });
  let manifest, zip;
  if (isDir) {
    ({ zip, manifest } = await build({ ...o, output: stvis }));
  } else {
    try {
      zip = new Uint8Array(fs.readFileSync(stvis));
      manifest = JSON.parse(new TextDecoder().decode(unzipSync(zip, { filter: f => f.name === 'manifest.json' })['manifest.json']));
    } catch (e) { usage(`${src} is no preset folder or .stvis file (${e.message})`); }
  }
  const slots = Object.create(null); // a colour takes three, each other param one
  let next = 0;
  for (const [id, p] of Object.entries(manifest.params ?? {})) { slots[id] = { at: next, color: p?.type === 'color' }; next += p?.type === 'color' ? 3 : 1; }
  const set = (o.set ?? []).flatMap(kv => {
    const [id, value] = kv.split('='), p = slots[id], v = !p ? null : p.color ? value?.match(/^#?([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i)?.slice(1).map(h => parseInt(h, 16) / 255) : value && Number.isFinite(+value) ? [+value] : null;
    if (!v) usage(`--set ${kv}: ${Object.entries(slots).map(([k, q]) => `${k}=${q.color ? '#rrggbb' : 'number'}`).join(', ') || 'this preset has no params'}`);
    return v.map((x, i) => [p.at + i, x]);
  });
  const times = o.at ? o.at.split(',').map(Number)
    : o.from !== undefined ? Array.from({ length: o.frames }, (_, i) => +o.from + i * (o.to - o.from) / Math.max(1, o.frames - 1)) : null;
  if (o.fast && !o.sized) [o.width, o.height] = [288, 512];
  if (o.reference) {
    if (o.audio || o.start) usage('--reference plays its own sound: no --audio, no --start');
    if (!fs.existsSync(o.reference)) usage(`--reference ${o.reference}: no such file`);
    [o.audio, o.song] = [o.reference, true];
  }
  o.pause ??= 2.5; // long enough to see a 1.25 s settle end
  o.play ??= 1;
  const resume = 10 + o.pause, other = resume + o.play; // the pause moves play, the new track and the first one's return; play the last two
  if (times?.some(t => !(t >= 0 && (o.song || t <= other + 18)))) usage(`--at, --from, --to: seconds from 0 to ${other + 18} (a pause at 10, play at ${resume}, another track at ${other}, the first one again at ${other + 10}), or of the whole song with --song`);
  if (o.song && (o.start || o.clip)) usage('--song plays the whole song and writes stills: no --start, no --clip');
  let r;
  try {
    r = await (await import('./preview.mjs')).preview(stvis, out, { ...o, set, times: times ?? (o.song ? [] : null), transparent: manifest.transparent, src: path.resolve(o._[1]), passes: manifest.passes.map(p => p.id), zip, manifest });
  } catch (e) {
    console.error(`ERROR [${e.code ?? 'E_INTERNAL'}] ${e.message}`);
    if (e.code === 'E_SHADER_COMPILE') for (const d of await wgslDiagnostics(unzipSync(new Uint8Array(fs.readFileSync(stvis))))) console.error(formatDiagnostic(d));
    process.exit(1);
  }
  for (const l of r.lines) console.log(l);
  if (r.whole.length) console.log(`WHOLE ${r.whole.join(' ')}`);
  console.log(`LOOK AT ${r.sheet}${o.reference ? ': each still of the preset over the video\'s sound above the video\'s frame of the same second' : times || o.song ? '' : `: ${['the track', 'the pause and resume', r.before && 'the same moments before your edit', !o.fast && 'one beat frame by frame, what moved (orange brighter, blue darker)'].filter(Boolean).join(', ')}`}; under it the spectrum and the picture's change`);
  if (r.clip) console.log(`clip with sound: ${r.clip}`);
  else if (o.clip && !times && !o.song) console.log('no clip: it needs ffmpeg (on the PATH, or npm install ffmpeg-static)');
  process.exit(0); // Dawn keeps the event loop alive
}

async function runShare(o) {
  const src = path.resolve(o._[1] ?? usage('share needs a preset folder or a .stvis file'));
  const isDir = fs.statSync(src, { throwIfNoEntry: false })?.isDirectory();
  if (!isDir && !fs.existsSync(src)) usage(`${src}: no such folder or file`);
  const tmp = isDir && fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_share_')), stvis = isDir ? path.join(tmp, 'preset.stvis') : src;
  let j;
  try {
    if (isDir) await build({ ...o, output: stvis });
    j = await (await import('./share.mjs')).share(new Uint8Array(fs.readFileSync(stvis)), { title: o.title, author: o.author });
  } catch (e) {
    console.error(`ERROR [${e.code === 'E_NETWORK' ? e.code : 'E_SHARE'}] ${e.message}`);
    process.exitCode = 1;
    return;
  } finally {
    if (tmp) fs.rmSync(tmp, { recursive: true, force: true });
  }
  console.log(`Shared "${j.name}": ${j.url}`);
  console.log(`Expires ${j.expires_at.slice(0, 10)} (in ${j.ttl_days} days); the same pack again keeps this link. Opens Stellio to import it: ${j.deep_link}`);
}

const o = parseArgs(process.argv.slice(2));
if (o._[0] === 'build') await build(o);
else if (o._[0] === 'share') await runShare(o);
else if (o._[0] === 'live') await runLive(o);
else if (o._[0] === 'preview') await runPreview(o);
else if (o._[0] === 'verify') {
  const f = path.resolve(o._[1] ?? usage('verify needs a .stvis file'));
  await runVerify(f, o, o.preview ? path.resolve(o.preview) : null);
} else usage(o._[0] ? `unknown command ${o._[0]}` : 'missing command');
