// stvis-pack live: the Browser Studio on this computer, showing a preset folder's latest build.
import fs from 'node:fs';
import http from 'node:http';
import { Readable } from 'node:stream';
import { STUDIO } from './engine.mjs';

// In the Studio's page: each build lands on the canvas, a failed one in the Studio's own error line.
const FEED = `<script type="module">
new EventSource('/live/builds').onmessage = async ({ data }) => {
  const { error } = JSON.parse(data);
  while (!window.__stvisPreview) await new Promise(r => setTimeout(r, 50));
  if (error) window.__stvisPreview.showError(error.code, error.message);
  else window.__stvisPreview.loadBytes(new Uint8Array(await (await fetch('/live/preset.stvis')).arrayBuffer()), 'your folder');
};
</script>`;

/** Serves the Studio at a local address (the page itself comes from stellio.ru) and calls pack() now and after each save: {zip} or {error}. */
export async function live(dir, port, pack) {
  const studio = new URL(STUDIO), pages = new Set();
  let last = null;
  const tell = res => last && res.write(`data: ${JSON.stringify({ error: last.error })}\n\n`);
  const server = http.createServer(async (req, res) => {
    try {
      if (req.url === '/live/preset.stvis') return res.end(last?.zip);
      if (req.url === '/live/builds') {
        res.writeHead(200, { 'content-type': 'text/event-stream' });
        pages.add(res);
        req.on('close', () => pages.delete(res));
        return tell(res);
      }
      if (req.url === '/') return res.writeHead(302, { location: studio.pathname }).end();
      const r = await fetch(new URL(req.url, studio), { method: req.method, duplex: 'half', body: /GET|HEAD/.test(req.method) ? null : req,
        headers: Object.fromEntries(['range', 'content-type'].filter(h => req.headers[h]).map(h => [h, req.headers[h]])) });
      const type = r.headers.get('content-type') ?? '';
      const head = Object.fromEntries(['content-type', 'content-range', 'accept-ranges'].filter(h => r.headers.has(h)).map(h => [h, r.headers.get(h)]));
      res.writeHead(r.status, head);
      if (type.startsWith('text/html')) res.end((await r.text()).replace('</body>', () => `${FEED}</body>`));
      else if (r.body) Readable.fromWeb(r.body).on('error', () => res.destroy()).pipe(res);
      else res.end();
    } catch (e) {
      if (!res.headersSent) res.writeHead(502);
      res.end(`${new URL(req.url, studio)}: ${e.cause?.message ?? e.message}`);
    }
  });
  await new Promise((ok, no) => server.on('error', no).listen(port, '127.0.0.1', ok));
  let building = false, again = false, timer = null;
  const build = async () => {
    if (building) { again = true; return; }
    building = true;
    do {
      again = false;
      const r = await pack();
      last = { zip: last?.zip, ...r, error: r.error };
      pages.forEach(tell);
    } while (again);
    building = false;
  };
  await build();
  fs.watch(dir, { recursive: true }, (_ev, f) => {
    if (f && /(^|[\\/])\.|\.stvis$/.test(f)) return;
    clearTimeout(timer);
    timer = setTimeout(build, 80);
  });
  return `http://127.0.0.1:${server.address().port}/`;
}
