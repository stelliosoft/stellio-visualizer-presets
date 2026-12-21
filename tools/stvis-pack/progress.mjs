// What a long step tells whoever watches the output (often an agent on another machine): what it does, the MB
// downloaded, a line every 10 s while it is at it, a time limit, and on failure what failed, where and what to do.
// These lines go to stderr; stdout keeps the results.
import http from 'node:http';
import { Worker } from 'node:worker_threads';

// Node's fetch goes past HTTPS_PROXY unless told to use it: a Node with http.setGlobalProxyFromEnv is told here, an
// older one by NODE_USE_ENV_PROXY=1 (where it has it).
const PROXY = ['HTTPS_PROXY', 'https_proxy', 'HTTP_PROXY', 'http_proxy'].find(k => process.env[k]);
if (PROXY && !process.env.NODE_USE_ENV_PROXY) http.setGlobalProxyFromEnv?.();

export const NET_TIMEOUT = 30e3;
const RETRY_AFTER = 2e3;

/** Rejects with `what` when the promise takes longer than ms. */
export function within(promise, ms, what) {
  let timer;
  return Promise.race([promise, new Promise((_, no) => { timer = setTimeout(() => no(new Error(what)), ms); })]).finally(() => clearTimeout(timer));
}

// A thread of its own: it speaks while the main one is blocked in npm, clang or an endless update.c.
const BEAT = `const { parentPort } = require('node:worker_threads'), fs = require('node:fs');
let now = null;
parentPort.on('message', m => { now = m && { ...m, since: Date.now(), told: Date.now() }; });
setInterval(() => {
  const t = Date.now();
  if (!now || t - now.told < now.every) return;
  now.told = t;
  fs.writeSync(2, '  still ' + now.what + ', ' + Math.round((t - now.since) / 1000) + ' s' + (now.count ? ', frame ' + now.count[0] : '') + '\\n');
}, 250);`;
let beat = null, current = null;

/**
 * Prints `what...`, then every `every` ms "still <what>, N s" (and the frame count[0] reached) until the returned
 * end(), which goes back to the step around this one.
 */
export function step(what, count = null, every = 10e3) {
  console.error(`${what}...`);
  if (!beat) (beat = new Worker(BEAT, { eval: true, execArgv: [] })).unref(); // no --input-type=module: BEAT is CommonJS
  const outer = current;
  current = { what, count, every };
  beat.postMessage(current);
  return () => { current = outer; beat.postMessage(outer); };
}

const mb = n => (n / 1048576).toFixed(1);

/** The failure's own words: undici's "fetch failed" hides them in its cause. */
function reason(e) {
  const c = e.cause;
  return c ? `${c.code ?? ''}${c.code && c.message ? ' ' : ''}${c.message && c.message !== c.code ? c.message : ''}`.trim() || e.message : e.message;
}

/** What to do when nothing comes from url's host. */
function hint(url) {
  const host = new URL(url).host;
  return `no network to ${host}: check \`curl -I ${url}\` works here, then retry; behind a proxy set HTTPS_PROXY`
    + (PROXY && !process.env.NODE_USE_ENV_PROXY && !http.setGlobalProxyFromEnv ? ` and NODE_USE_ENV_PROXY=1 (Node ${process.version} skips ${PROXY} without it) or use a newer Node` : '');
}

const netError = (message, extra) => Object.assign(new Error(message + (extra ? `; ${extra}` : '')), { code: 'E_NETWORK' });

/** One fetch: the answer's headers within `timeout` ms, or the failure's words. */
async function once(url, init, timeout) {
  const ac = new AbortController(), timer = setTimeout(() => ac.abort(), timeout);
  try {
    const r = await fetch(url, { ...init, signal: ac.signal });
    if (r.status < 500) return { r, ac };
    await r.body?.cancel(); // else its socket waits for it
    return { failure: `HTTP ${r.status}` };
  } catch (e) {
    return { failure: ac.signal.aborted ? `no answer in ${timeout / 1000} s` : reason(e) };
  } finally {
    clearTimeout(timer);
  }
}

const UPDATE = 'the address may have moved: update stvis-pack (npm install https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz)';

/** The error after the second try; a 5xx is the server's, the rest the network's. */
function gaveUp(what, url, failure, extra) {
  return netError(`${what} did not come from ${url} (${failure}, tried twice): ${/^HTTP 5/.test(failure) ? `${new URL(url).host} is failing: retry later` : hint(url)}`, extra);
}

/**
 * fetch with a time limit for the answer's headers and one retry after a network failure, a time-out or a 5xx.
 * The body is the caller's to read (abort() drops it). `what` names the thing in the error; `extra` adds what else the
 * reader can do.
 */
export async function request(url, init = {}, { what = String(url), extra = '', timeout = NET_TIMEOUT } = {}) {
  for (let attempt = 1; ; attempt++) {
    const { r, ac, failure } = await once(url, init, timeout);
    if (r) return Object.assign(r, { abort: () => ac.abort() });
    if (attempt === 2) throw gaveUp(what, url, failure, extra);
    console.error(`  ${what}: ${failure}, trying again in ${RETRY_AFTER / 1000} s`);
    await new Promise(r => setTimeout(r, RETRY_AFTER));
  }
}

/**
 * A whole download or an error: a login page or half a file never reaches the cache. Prints its size as it goes;
 * no byte for `timeout` ms is a failure, tried once more, as is a network failure; a page that is not the file (`good`
 * says no) or a 404 is not tried again.
 */
export async function download(url, good, { what = String(url), extra = '', timeout = NET_TIMEOUT } = {}) {
  for (let attempt = 1; ; attempt++) {
    let { r, ac, failure } = await once(url, {}, timeout);
    if (r && !r.ok) throw netError(`${what} did not come from ${url}: HTTP ${r.status}${r.status === 404 ? `: ${UPDATE}` : ''}`, extra);
    if (r) {
      const total = +r.headers.get('content-length') || 0, parts = [];
      let got = 0, told = Date.now(), timer;
      const stall = () => { clearTimeout(timer); timer = setTimeout(() => { failure = `stopped at ${mb(got)} MB, nothing for ${timeout / 1000} s`; ac.abort(); }, timeout); };
      try {
        stall();
        for await (const chunk of r.body) {
          parts.push(chunk);
          got += chunk.length;
          stall();
          if (Date.now() - told > 2000) { told = Date.now(); console.error(`  ${what}: ${mb(got)}${total ? ` of ${mb(total)}` : ''} MB`); }
        }
      } catch (e) {
        failure ??= reason(e);
      } finally {
        clearTimeout(timer);
      }
      if (!failure) {
        const b = Buffer.concat(parts);
        if (!good(b)) throw netError(`${what} from ${url} is not the file asked for (${b.length} bytes, a web page?): ${UPDATE}`, extra);
        return b;
      }
    }
    if (attempt === 2) throw gaveUp(what, url, failure, extra);
    console.error(`  ${what}: ${failure}, trying again in ${RETRY_AFTER / 1000} s`);
    await new Promise(r => setTimeout(r, RETRY_AFTER));
  }
}
