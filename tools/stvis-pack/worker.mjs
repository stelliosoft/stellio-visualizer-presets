// The packer in the Browser Studio's Web Worker, shaders only. Message {id, files, ready} → {id, ok: true, zip, warnings,
// timings} or {id, ok: false, code, message, diagnostics}. update.c is not compiled here: the update.wasm of the bundle
// `ready` serves while its C source is this one's. sokol-shdc loads on the first pack.
import { createPacker, PackError } from './packer.mjs';
import SokolShdc from './sokol-shdc/sokol-shdc.mjs';

let packer = null;
function getPacker() {
  packer ??= (async () => {
    const at = f => new URL(f, import.meta.url);
    const txt = f => fetch(at(f)).then(r => { if (!r.ok) throw new Error(`${f}: HTTP ${r.status}`); return r.text(); });
    const [shdcModule, common, vert, frag, comp] = await Promise.all([
      WebAssembly.compileStreaming(fetch(at('sokol-shdc/sokol-shdc.wasm'))),
      ...['common', 'vert', 'frag', 'comp'].map(s => txt(`prelude/stvis_prelude.${s}.glsl`)),
    ]);
    return createPacker({ shdcFactory: SokolShdc, shdcModule, loadClang,
      prelude: { common, vert, frag, comp } });
  })();
  packer.catch(() => { packer = null; }); // a failed download is retried by the next pack
  return packer;
}

async function loadClang() {
  const message = 'the C code changed: the stvis-pack tool on your computer builds it (npx stvis-pack build)';
  throw new PackError('E_WASM_ABI', message, [{ file: 'update.c', line: 0, col: 0, severity: 'error', code: 'E_WASM_ABI', message }]);
}

self.onmessage = async ({ data }) => {
  const head = { id: data.id };
  try {
    const p = await getPacker();
    const r = await p.pack(data.files, { ready: data.ready });
    self.postMessage({ ...head, ok: true, zip: r.zip, warnings: r.warnings, timings: r.timings }, [r.zip.buffer]);
  } catch (e) {
    self.postMessage(e instanceof PackError
      ? { ...head, ok: false, code: e.code, message: e.message, diagnostics: e.diagnostics }
      : { ...head, ok: false, code: 'E_INTERNAL', message: e?.message ?? String(e), diagnostics: [] });
  }
};
