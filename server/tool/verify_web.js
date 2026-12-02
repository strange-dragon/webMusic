#!/usr/bin/env node
// Checks what a browser actually receives from the running server, without
// launching one:
//
//   1. the entry page must point CanvasKit at the local build (gstatic.com is
//      slow or unreachable from mainland China and leaves a blank page);
//   2. every gzip response must decode back to the exact bytes on disk
//      (SHA-256), so a broken stream can't pass as "smaller";
//   3. a repeat visit must be a 304 with an empty body;
//   4. report the first-load byte budget before/after compression.
//
// Usage: node server/tool/verify_web.js [baseUrl]
// Exit code 1 if any check fails.

const http = require('http');
const zlib = require('zlib');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const BASE = process.argv[2] || process.env.YPM_BASE || 'http://127.0.0.1:8099';
const WEB = process.env.YPM_WEB || path.resolve(__dirname, '../../build/web');

function get(pathname, headers = {}) {
  return new Promise((resolve, reject) => {
    const url = new URL(pathname, BASE);
    const t0 = process.hrtime.bigint();
    const req = http.get(url, { headers }, (res) => {
      const chunks = [];
      res.on('data', (c) => chunks.push(c));
      res.on('end', () => {
        resolve({
          status: res.statusCode,
          headers: res.headers,
          body: Buffer.concat(chunks),
          ms: Number(process.hrtime.bigint() - t0) / 1e6,
        });
      });
    });
    req.setTimeout(30000, () => req.destroy(new Error('timeout: ' + pathname)));
    req.on('error', reject);
  });
}

const sha = (buf) => crypto.createHash('sha256').update(buf).digest('hex').slice(0, 16);
const kb = (n) => (n / 1024).toFixed(1) + ' KB';
const mb = (n) => (n / 1024 / 1024).toFixed(2) + ' MB';
const size = (n) => (n >= 1024 * 1024 ? mb(n) : kb(n));

const failures = [];
function check(ok, label, detail) {
  if (!ok) failures.push(label + (detail ? ' — ' + detail : ''));
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${label}${detail ? '  [' + detail + ']' : ''}`);
}

async function main() {
  console.log(`base = ${BASE}`);
  console.log(`web  = ${WEB}\n`);

  // 1. entry point ─────────────────────────────────────────────────────────
  const index = await get('/', { 'accept-encoding': 'gzip' });
  const html = (index.headers['content-encoding'] === 'gzip'
    ? zlib.gunzipSync(index.body)
    : index.body
  ).toString('utf8');
  check(index.status === 200, 'index.html responds 200', `${index.status}, ${index.ms.toFixed(0)} ms`);
  check(
    html.includes("canvasKitBaseUrl: 'canvaskit/'"),
    'CanvasKit is pinned to the local build',
    html.includes('canvasKitBaseUrl') ? 'found' : 'missing'
  );
  check(
    !/<script[^>]+src="flutter_bootstrap\.js"/.test(html),
    'the CDN-defaulting bootstrap script is gone'
  );

  // 2. resources: bytes, integrity, conditional GET ───────────────────────
  // Chrome loads a trimmed CanvasKit (`chromium/`); Gecko and WebKit fall back
  // to the full one at the root, so both have to be servable.
  const resources = [
    { p: '/main.dart.js', chrome: true },
    { p: '/pip.js', chrome: true },
    { p: '/canvaskit/chromium/canvaskit.js', chrome: true },
    { p: '/canvaskit/chromium/canvaskit.wasm', chrome: true },
    { p: '/canvaskit/canvaskit.js' },
    { p: '/canvaskit/canvaskit.wasm' },
    { p: '/assets/assets/icons/play.svg' },
    { p: '/favicon.png' },
  ];

  console.log('\nresource'.padEnd(42) + 'wire'.padStart(10) + 'disk'.padStart(10) +
    '  enc   sha  304');
  let wire = 0;
  let disk = 0;

  for (const { p, chrome } of resources) {
    const res = await get(p, { 'accept-encoding': 'gzip' });
    if (res.status !== 200) {
      check(false, `${p} responds 200`, `${res.status}`);
      continue;
    }
    const encoded = res.headers['content-encoding'] === 'gzip';
    let body = res.body;
    if (encoded) {
      try {
        body = zlib.gunzipSync(res.body);
      } catch (e) {
        check(false, `${p} gzip stream decodes`, e.message);
        continue;
      }
    }
    const local = fs.readFileSync(path.join(WEB, p.replace(/^\//, '')));
    const same = sha(body) === sha(local) && body.length === local.length;
    check(same, `${path.basename(p)} decodes to the exact file`, `${body.length} B, sha ${sha(body)}`);

    // Only the rows Chrome actually fetches count toward the budget; the full
    // CanvasKit above is for Gecko/WebKit.
    if (chrome) {
      wire += res.body.length;
      disk += local.length;
    }

    const again = await get(p, {
      'accept-encoding': 'gzip',
      'if-none-match': res.headers.etag || '',
    });
    const notModified = again.status === 304 && again.body.length === 0;
    check(notModified, `${path.basename(p)} repeat visit is 304/0 B`, `${again.status}, ${again.body.length} B`);

    console.log(
      (p + (chrome ? ' *' : '')).padEnd(42) +
      size(res.body.length).padStart(10) +
      size(local.length).padStart(10) +
      '  ' + (encoded ? 'gzip' : ' -- ') +
      '  ' + (same ? ' ok ' : 'BAD ') +
      '  ' + (notModified ? ' ok' : 'BAD')
    );
  }

  // 3. fonts, as an upper bound: Flutter only fetches the faces it renders.
  const fontsDir = path.join(WEB, 'assets/assets/fonts');
  const fonts = fs.existsSync(fontsDir)
    ? fs.readdirSync(fontsDir).filter((f) => /\.(ttf|otf)$/.test(f))
    : [];
  let fontWire = 0;
  let fontDisk = 0;
  for (const f of fonts) {
    const res = await get('/assets/assets/fonts/' + f, { 'accept-encoding': 'gzip' });
    if (res.status !== 200) continue;
    let body = res.body;
    if (res.headers['content-encoding'] === 'gzip') {
      try {
        body = zlib.gunzipSync(res.body);
      } catch (e) {
        check(false, `${f} gzip stream decodes`, e.message);
        continue;
      }
    }
    fontWire += res.body.length;
    fontDisk += body.length;
  }
  check(fontWire > 0 && fontWire < fontDisk, 'fonts are compressed too',
    `${fonts.length} faces, ${size(fontDisk)} → ${size(fontWire)}`);

  // 4. budget ─────────────────────────────────────────────────────────────
  const overhead = 120 * 1024; // manifest, icons, service worker
  console.log('\nfirst load in Chrome (* rows) + fonts + ~120 KB misc:');
  console.log(`  uncompressed : ${size(disk + fontDisk + overhead)}`);
  console.log(`  compressed   : ${size(wire + fontWire + overhead)}`);
  console.log(`  saved        : ${(100 - ((wire + fontWire + overhead) / (disk + fontDisk + overhead)) * 100).toFixed(0)}%`);

  console.log('\n' + (failures.length ? `${failures.length} check(s) FAILED` : 'all checks passed'));
  if (failures.length) {
    for (const f of failures) console.log('  - ' + f);
    process.exitCode = 1;
  }
}

main().catch((e) => {
  console.error('FAILED:', e.message);
  process.exitCode = 1;
});
