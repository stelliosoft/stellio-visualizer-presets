// The packer in the Browser Studio's Web Worker. Message {id, files, ready} → {id, sourceHash, ok: true, zip, warnings,
// timings} or {id, sourceHash, ok: false, code, message, diagnostics}. sokol-shdc loads on the first pack, clang only for
// an update.c that differs from the one in the bundle `ready`; {id, compilerMB} says its download starts.
import { createPacker, PackError, sourceHash } from './packer.mjs';
import SokolShdc from './sokol-shdc/sokol-shdc.mjs';

let packer = null, packing = 0;
function getPacker() {
  packer ??= (async () => {
    const at = f => new URL(f, import.meta.url);
    const txt = f => fetch(at(f)).then(r => { if (!r.ok) throw new Error(`${f}: HTTP ${r.status}`); return r.text(); });
    const [shdcModule, common, vert, frag, comp, abiHeader] = await Promise.all([
      WebAssembly.compileStreaming(fetch(at('sokol-shdc/sokol-shdc.wasm'))),
      ...['common', 'vert', 'frag', 'comp'].map(s => txt(`prelude/stvis_prelude.${s}.glsl`)),
      txt('include/stvis_abi.h'),
    ]);
    return createPacker({ shdcFactory: SokolShdc, shdcModule, loadClang,
      prelude: { common, vert, frag, comp }, abiHeader });
  })();
  packer.catch(() => { packer = null; }); // a failed download is retried by the next pack
  return packer;
}

let clang = null;
async function loadClang() {
  if (clang) return clang;
  const { compilerMB, load } = await import('./clang.mjs');
  self.postMessage({ id: packing, compilerMB });
  try {
    clang = await load();
  } catch (e) {
    throw new Error(`the C compiler (${compilerMB} MB) did not download, check the connection: ${e?.message ?? e}`);
  }
  return clang;
}

self.onmessage = async ({ data }) => {
  const head = { id: data.id, sourceHash: await sourceHash(data.files) };
  try {
    const p = await getPacker();
    packing = data.id;
    const r = await p.pack(data.files, { ready: data.ready });
    self.postMessage({ ...head, ok: true, zip: r.zip, warnings: r.warnings, timings: r.timings }, [r.zip.buffer]);
  } catch (e) {
    self.postMessage(e instanceof PackError
      ? { ...head, ok: false, code: e.code, message: e.message, diagnostics: e.diagnostics }
      : { ...head, ok: false, code: 'E_INTERNAL', message: e?.message ?? String(e), diagnostics: [] });
  }
};
