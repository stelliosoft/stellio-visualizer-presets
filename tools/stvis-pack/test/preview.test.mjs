// What the preview tells of a pause from the frames alone, and which passes a frame nobody looks at may leave out.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { idlePasses } from '../engine.mjs';
import { pauseLines, timeline } from '../preview.mjs';

const FPS = 60, PAUSE = 10 * FPS, PLAY = 12.5 * FPS;

/** 4x4 grey frames of the given levels, and each one's change from the one before (0..100). */
function film(level) {
  const frames = Array.from({ length: 14 * FPS }, (_, f) => ({ w: 4, h: 4, px: new Uint8Array(48).fill(level(f)) }));
  return { frames, change: frames.map((s, f) => (f ? Math.abs(s.px[0] - frames[f - 1].px[0]) / 2.55 : 0)) };
}
const playing = f => 128 + Math.round(60 * Math.sin(f / 5)); // moves every frame
function lines(level) {
  timeline(2.5, 1);
  const { frames, change } = film(level), out = [];
  pauseLines(out, frames, change);
  return out.join('\n');
}

test('a preset that stops dead on pause is told so, as a warning', () => {
  const out = lines(f => playing(f < PAUSE ? f : f < PLAY ? PAUSE - 1 : f));
  assert.match(out, /after the pause: FROZE AT ONCE, at rest 0\.00 s in, holding the last playing picture \(a warning/);
});

test('one that eases to rest says when it rests; a jump into the pause and out of it is named', () => {
  const ease = f => (f < PAUSE ? playing(f) : f < PAUSE + FPS ? Math.round(200 - 100 * (1 - (f - PAUSE) / FPS) ** 2) : f < PLAY ? 200 : playing(f));
  const out = lines(f => (f === PAUSE ? 0 : ease(f)));
  assert.match(out, /pause: its first frame changes by \d+\.\d \(a playing frame changes by \d\.\d\): A JUMP INTO THE PAUSE/);
  assert.match(out, /after the pause: at rest 0\.[89]\d s in; nothing visible in its last 0\.5 s/);
  assert.match(out, /resume: its first frame changes by \d+\.\d, more than any playing frame \(4\.7\): A JUMP OUT OF THE PAUSE \(a warning/);
});

test('one still moving at the end of the pause says so; a drift nobody sees is no fault', () => {
  assert.match(lines(playing), /after the pause: STILL MOVING after 2\.5 s/);
  assert.match(lines(f => (f < PAUSE ? playing(f) : 128 + (f % 2))), /after the pause: still drifting after 2\.5 s, unseen/);
});

test('a resume that changes a frame no more than the playing beats did is no jump', () => {
  // quiet before the pause, beats of 60 levels earlier: the sound coming back may move as much as a beat
  const beats = f => (f < PAUSE - FPS ? (f % 30 === 0 ? 200 : 140) : f < PAUSE ? 140 + (f % 2) : f < PLAY ? 140 : 190);
  assert.match(lines(beats), /resume: its first frame changes by 19\.6\n?$/);
});

test('a frame nobody looks at leaves out the passes nothing later reads', () => {
  const afterring = { targets: { waves: { feedback: true }, lightfield: {}, halo: {} }, passes: [
    { target: 'waves', reads: ['waves:prev', 'audio'] }, { target: 'lightfield', reads: ['waves'] },
    { target: 'halo', reads: ['lightfield'] }, { target: 'screen', reads: ['lightfield', 'halo'] }] };
  assert.deepEqual([...idlePasses(afterring)].sort(), [1, 2, 3]);
  // a trail that reads this frame's light keeps the light's pass; a compute pass always runs
  const trail = { targets: { light: {}, trail: { feedback: true } }, passes: [
    { compute: 'move' }, { target: 'light', reads: [] }, { target: 'trail', reads: ['trail:prev', 'light'] }, { target: 'screen', reads: ['trail'] }] };
  assert.deepEqual([...idlePasses(trail)], [3]);
});

test('a draft at 30 fps tells the freeze too, though its frames rest a step later', async () => {
  const { setFps } = await import('../engine.mjs');
  setFps(30);
  try {
    timeline(2.5, 1);
    const p = 10 * 30, q = 12.5 * 30, level = f => playing(f < p + 8 ? f : f < q ? p + 8 : f); // still 0.27 s in, as a frozen preset at 30 fps
    const frames = Array.from({ length: 14 * 30 }, (_, f) => ({ w: 4, h: 4, px: new Uint8Array(48).fill(level(f)) }));
    const out = [];
    pauseLines(out, frames, frames.map((s, f) => (f ? Math.abs(s.px[0] - frames[f - 1].px[0]) / 2.55 : 0)));
    assert.match(out.join('\n'), /after the pause: FROZE AT ONCE, at rest 0\.27 s in/);
  } finally { setFps(60); }
});
