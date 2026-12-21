// PRESETS.md lists every preset folder (one with a manifest.json) once, and nothing else; the skill names no preset of
// presets/ (`pack/id` or `id` in backticks: it points at PRESETS.md), so neither can drift from the folders.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const folders = fs.readdirSync(path.join(root, 'presets'), { withFileTypes: true }).filter((p) => p.isDirectory())
  .flatMap((pack) => fs.readdirSync(path.join(root, 'presets', pack.name))
    .filter((id) => fs.existsSync(path.join(root, 'presets', pack.name, id, 'manifest.json')))
    .map((id) => `${pack.name}/${id}`));

test('PRESETS.md has one entry per preset folder', () => {
  const entries = [...fs.readFileSync(path.join(root, 'PRESETS.md'), 'utf8').matchAll(/^- `([^`]+)` \*\*[^*]+\*\*: \S/gm)].map((m) => m[1]);
  assert.deepEqual(entries.filter((e, i) => entries.indexOf(e) !== i), [], 'listed twice');
  assert.deepEqual(folders.filter((f) => !entries.includes(f)), [], 'preset folders without a PRESETS.md entry (- `pack/id` **Name**: what it shows. Learn: ...)');
  assert.deepEqual(entries.filter((e) => !folders.includes(e)), [], 'PRESETS.md entries without a preset folder');
});

test('the skill names no preset of presets/', () => {
  const skill = path.join(root, 'skill', 'stvis-preset');
  const named = fs.readdirSync(skill, { recursive: true }).filter((f) => f.endsWith('.md')).flatMap((f) => {
    const text = fs.readFileSync(path.join(skill, f), 'utf8');
    return folders.filter((p) => text.includes(p) || text.includes(`\`${p.split('/')[1]}\``)).map((p) => `${f}: ${p}`);
  });
  assert.deepEqual(named, [], 'point at PRESETS.md instead');
});
