// The packer in the Browser Studio's Web Worker. Message {id, files} → {id, sourceHash, ok: true, zip, warnings, timings}
// or {id, sourceHash, ok: false, code, message, diagnostics}. sokol-shdc loads on the first pack, clang only for an update.c.
import { createPacker, PackError, sourceHash } from './packer.mjs';
import SokolShdc from './sokol-shdc/sokol-shdc.mjs';

let packer = null;
function getPacker() {
  packer ??= (async () => {
    const at = f => new URL(f, import.meta.url);
    const txt = f => fetch(at(f)).then(r => { if (!r.ok) throw new Error(`${f}: HTTP ${r.status}`); return r.text(); });
    const [shdcModule, common, vert, frag, comp, abiHeader] = await Promise.all([
      WebAssembly.compileStreaming(fetch(at('sokol-shdc/sokol-shdc.wasm'))),
      ...['common', 'vert', 'frag', 'comp'].map(s => txt(`prelude/stvis_prelude.${s}.glsl`)),
      txt('include/stvis_abi.h'),
    ]);
    return createPacker({ shdcFactory: SokolShdc, shdcModule, loadClang: async () => (await import('./clang.mjs')).runClang,
      prelude: { common, vert, frag, comp }, abiHeader });
  })();
  packer.catch(() => { packer = null; }); // a failed download is retried by the next pack
  return packer;
}

self.onmessage = async ({ data }) => {
  const head = { id: data.id, sourceHash: await sourceHash(data.files) };
  try {
    const r = await (await getPacker()).pack(data.files);
    self.postMessage({ ...head, ok: true, zip: r.zip, warnings: r.warnings, timings: r.timings }, [r.zip.buffer]);
  } catch (e) {
    self.postMessage(e instanceof PackError
      ? { ...head, ok: false, code: e.code, message: e.message, diagnostics: e.diagnostics }
      : { ...head, ok: false, code: 'E_INTERNAL', message: String(e?.stack ?? e), diagnostics: [] });
  }
};
