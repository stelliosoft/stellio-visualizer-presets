// Worker thread for parallel sokol-shdc shader compilation in Node (receives a shared WebAssembly.Module).
import { parentPort, workerData } from 'node:worker_threads';
import SokolShdc from './sokol-shdc/sokol-shdc.mjs';

const { shdcModule } = workerData;
let shdc = null, seq = 0;
const log = { out: '', err: '' };

async function run({ name, src, args }) {
  if (!shdc) {
    shdc = await SokolShdc({
      instantiateWasm: (imports, ok) => { WebAssembly.instantiate(shdcModule, imports).then(i => ok(i, shdcModule)); return {}; },
      print: s => { log.out += s + '\n'; },
      printErr: s => { log.err += s + '\n'; },
    });
  }
  log.out = log.err = '';
  const dir = `/w${seq++}`;
  shdc.FS.mkdir(dir);
  shdc.FS.writeFile(`${dir}/${name}.glsl`, src);
  let code;
  const exitCode = process.exitCode;
  try {
    code = shdc.callMain(['-i', `${dir}/${name}.glsl`, '-o', `${dir}/${name}`, ...args]);
  } catch (e) {
    code = e?.status ?? 1;
    shdc = null;
  } finally {
    process.exitCode = exitCode;
  }
  const out = {};
  if (shdc) {
    for (const f of shdc.FS.readdir(dir)) {
      if (f === '.' || f === '..') continue;
      if (f.startsWith(`${name}_prog_`)) {
        out[f] = shdc.FS.readFile(`${dir}/${f}`, f.includes('_spirv_vk_') ? {} : { encoding: 'utf8' });
      }
      shdc.FS.unlink(`${dir}/${f}`);
    }
    shdc.FS.rmdir(dir);
  }
  if (code !== 0) return { ok: false, log: (log.err + log.out).replaceAll(`${dir}/`, '') };
  return { ok: true, files: out };
}

parentPort.on('message', async msg => {
  try {
    parentPort.postMessage({ id: msg.id, ...(await run(msg)) });
  } catch (e) {
    parentPort.postMessage({ id: msg.id, ok: false, log: e?.message ?? String(e) });
  }
});
