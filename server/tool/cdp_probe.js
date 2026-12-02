// Minimal Chrome DevTools Protocol harness: loads a URL, prints console output
// and uncaught exceptions, then saves a screenshot. No npm dependencies.
//
//   node cdp_probe.js <url> [screenshot.png] [waitMs]
const { spawn } = require('child_process');
const fs = require('fs');

const CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const url = process.argv[2] || 'http://127.0.0.1:8099/';
const shot = process.argv[3] || '/tmp/cdp.png';
const waitMs = Number(process.argv[4] || 12000);
const port = 9333;

// CDP_HEADFUL=1 runs a real window — the only way to get a real Picture-in-Picture
// window, which headless Chrome does not have.
const headful = process.env.CDP_HEADFUL === '1';
const chrome = spawn(CHROME, [
  ...(headful ? [] : ['--headless=new']),
  '--disable-gpu',
  '--enable-unsafe-swiftshader',
  '--no-first-run',
  '--no-default-browser-check',
  '--user-data-dir=/tmp/cdp-profile-' + process.pid,
  `--window-size=${process.env.CDP_W || 1440},${process.env.CDP_H || 900}`,
  `--remote-debugging-port=${port}`,
  'about:blank',
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function targets() {
  for (let i = 0; i < 60; i++) {
    try {
      const r = await fetch(`http://127.0.0.1:${port}/json/list`);
      const j = await r.json();
      const page = j.find((t) => t.type === 'page');
      if (page) return page;
    } catch (_) {}
    await sleep(200);
  }
  throw new Error('no devtools target');
}

function fmt(args) {
  return (args || [])
    .map((a) => {
      if (a.type === 'string') return a.value;
      if (a.value !== undefined) return JSON.stringify(a.value);
      if (a.description) return a.description;
      return a.type;
    })
    .join(' ');
}

(async () => {
  // If the renderer dies, every pending CDP call hangs and node would exit
  // silently with the event loop empty — print what we have and leave.
  setTimeout(() => {
    console.log('WATCHDOG: no result in 30s');
    console.log(logs.length ? logs.join('\n') : '(no console output)');
    try { chrome.kill(); } catch (_) {}
    process.exit(2);
  }, 30000);
  const page = await targets();
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  let id = 0;
  const pending = new Map();
  const send = (method, params = {}) =>
    new Promise((resolve) => {
      const msgId = ++id;
      pending.set(msgId, resolve);
      ws.send(JSON.stringify({ id: msgId, method, params }));
    });

  const logs = [];
  ws.onmessage = (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.id && pending.has(msg.id)) {
      pending.get(msg.id)(msg.result);
      pending.delete(msg.id);
      return;
    }
    if (msg.method === 'Runtime.consoleAPICalled') {
      logs.push(`[console.${msg.params.type}] ${fmt(msg.params.args)}`);
    } else if (msg.method === 'Runtime.exceptionThrown') {
      const d = msg.params.exceptionDetails;
      const text = d.exception?.description || d.text;
      logs.push(`[exception] ${text}`);
    } else if (msg.method === 'Inspector.targetCrashed') {
      logs.push('[crash] renderer target crashed');
    } else if (msg.method === 'Log.entryAdded') {
      const e = msg.params.entry;
      if (e.level === 'error' || e.level === 'warning') {
        logs.push(`[log.${e.level}] ${e.text} ${e.url || ''}`);
      }
    }
  };

  ws.onerror = (e) => console.log('WS ERROR: ' + (e && e.message ? e.message : e));
  await new Promise((resolve, reject) => {
    ws.onopen = resolve;
    setTimeout(() => reject(new Error('websocket did not open')), 8000);
  });
  await send('Runtime.enable');
  await send('Log.enable');
  await send('Page.enable');
  // Optional 5th argument: "name=value" for a cookie to set before loading, so
  // a signed-in state can be probed without driving the login form.
  const cookie = process.argv[5];
  if (cookie) {
    await send('Network.enable');
    const [name, ...rest] = cookie.split('=');
    await send('Network.setCookie', {
      name,
      value: rest.join('='),
      domain: new URL(url).hostname,
      path: '/',
    });
  }
  await send('Page.navigate', { url });
  await sleep(waitMs);

  // CDP_CLICKS: "x,y;x2,y2" clicks (in CSS pixels) before the shot — enough to
  // open a page the in-memory router only reaches by tapping.
  for (const pair of (process.env.CDP_CLICKS || '').split(';')) {
    const [x, y] = pair.split(',').map(Number);
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
    // Move first: Flutter only reveals row controls (play, favourite) on hover,
    // so a click with no preceding move can miss them entirely.
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
    await sleep(250);
    for (const type of ['mousePressed', 'mouseReleased']) {
      await send('Input.dispatchMouseEvent', {
        type,
        x,
        y,
        button: 'left',
        clickCount: 1,
      });
      await sleep(60);
    }
    await sleep(1500);
  }

  // CDP_SWEEP: "x0,x1,y,step[;x0,x1,y2,step]" — click along a row and stop at
  // the first point where the mini window reports open. Flutter paints into a
  // canvas, so there is no element to measure; the screenshot is also scaled,
  // which makes a single guessed coordinate unreliable. A short sweep settles
  // it in one browser session instead of one session per guess.
  outer: for (const group of (process.env.CDP_SWEEP || '').split(';')) {
    const [x0, x1, sy, step] = group.split(',').map(Number);
    if (!Number.isFinite(x0) || !Number.isFinite(x1)) continue;
    // Both directions: sweeping right-to-left stays clear of panels that open
    // over the bar (the queue button) before reaching the target.
    const dir = x1 < x0 ? -1 : 1;
    const stride = Math.abs(step || 8) * dir;
    for (let x = x0; dir > 0 ? x <= x1 : x >= x1; x += stride) {
      await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y: sy });
      await sleep(160);
      for (const type of ['mousePressed', 'mouseReleased']) {
        await send('Input.dispatchMouseEvent', { type, x, y: sy, button: 'left', clickCount: 1 });
        await sleep(50);
      }
      await sleep(500);
      const r = await send('Runtime.evaluate', {
        expression: '!!(window.ypmPip && window.ypmPip.isOpen())',
        returnByValue: true,
      });
      if (r?.result?.value) {
        console.log('SWEEP HIT: x=' + x + ' y=' + sy);
        break outer;
      }
    }
  }

  // CDP_HOVER: "x,y" — move only, no click. Hover-revealed controls give a
  // visual confirmation that a coordinate actually lands on the widget.
  if (process.env.CDP_HOVER) {
    const [hx, hy] = process.env.CDP_HOVER.split(',').map(Number);
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: hx, y: hy });
    await sleep(700);
  }

  // CDP_SCROLL: pixels to scroll down before the shot (settings sections below
  // the fold, library lists). Flutter scrolls its own container, so a wheel
  // event at the centre is what reaches it.
  const scroll = Number(process.env.CDP_SCROLL || 0);
  if (scroll > 0) {
    await send('Input.dispatchMouseEvent', {
      type: 'mouseWheel',
      x: 720,
      y: 500,
      deltaX: 0,
      deltaY: scroll,
    });
    await sleep(1200);
  }

  // Ask the app how it's doing: how many canvas elements, any flutter error text.
  const probe = await send('Runtime.evaluate', {
    expression: `JSON.stringify({
      title: document.title,
      canvases: document.querySelectorAll('canvas').length,
      bodyText: (document.body.innerText || '').slice(0, 300),
      glassPane: !!document.querySelector('flt-glass-pane, flutter-view'),
      pipBridge: typeof (window.ypmPip && window.ypmPip.version),
      pipAvailable: !!(window.ypmPip && window.ypmPip.available()),
      pipOpen: !!(window.ypmPip && window.ypmPip.isOpen()),
      pipPreview: !!document.querySelector('iframe[title="mini player preview"]'),
      size: [window.innerWidth, window.innerHeight]
    })`,
    returnByValue: true,
  });
  console.log('PAGE: ' + (probe?.result?.value || ''));

  // CDP_EVAL: a JS expression whose value is printed, for asserting things a
  // screenshot can't show (the bridge exists, a window reports open, ...).
  const expr = process.env.CDP_EVAL;
  if (expr) {
    const out = await send('Runtime.evaluate', {
      expression: expr,
      returnByValue: true,
      awaitPromise: true,
      // Document PiP needs transient activation; this makes the evaluate call
      // count as a user gesture, so open() can be probed without a real click.
      userGesture: process.env.CDP_USER_GESTURE === '1',
    });
    const value = out?.result?.value;
    const text = out?.result?.description;
    console.log('EVAL: ' + (value !== undefined ? JSON.stringify(value) : text || ''));
    if (out?.exceptionDetails) {
      console.log('EVAL ERROR: ' + (out.exceptionDetails.exception?.description || out.exceptionDetails.text));
    }
  }

  // Capture 1:1 with the CSS viewport. Without an explicit clip Chrome can
  // return a scaled image, and every coordinate read off it is then wrong.
  const vp = await send('Runtime.evaluate', {
    expression: '[innerWidth, innerHeight]',
    returnByValue: true,
  });
  const [vw, vh] = vp?.result?.value || [0, 0];
  const shotParams = vw > 0
    ? { format: 'png', clip: { x: 0, y: 0, width: vw, height: vh, scale: 1 }, captureBeyondViewport: true }
    : { format: 'png' };
  const buf = await send('Page.captureScreenshot', shotParams);
  if (buf?.data) fs.writeFileSync(shot, Buffer.from(buf.data, 'base64'));

  // CDP_TARGETS=1 lists every debuggable target. A Document PiP window shows up
  // as its own target, which is the only way to screenshot it — the opener
  // page's screenshot never contains another window.
  if (process.env.CDP_TARGETS === '1') {
    // Give a freshly opened PiP window a beat to paint before we look for it.
    if (process.env.CDP_PIP_SHOT) await sleep(1200);
    const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
    console.log('TARGETS: ' + JSON.stringify(list.map((t) => ({ id: t.id, type: t.type, title: t.title, url: t.url }))));
    const pip = list.find((t) => t.id !== page.id && t.type === 'page');
    if (pip && process.env.CDP_PIP_SHOT) {
      const pws = new WebSocket(pip.webSocketDebuggerUrl);
      let pid = 0;
      const ppending = new Map();
      pws.onmessage = (ev) => {
        const msg = JSON.parse(ev.data);
        if (msg.id && ppending.has(msg.id)) {
          ppending.get(msg.id)(msg.result);
          ppending.delete(msg.id);
        }
      };
      const psend = (method, params = {}) =>
        new Promise((resolve) => {
          const msgId = ++pid;
          ppending.set(msgId, resolve);
          pws.send(JSON.stringify({ id: msgId, method, params }));
        });
      await new Promise((r) => (pws.onopen = r));
      // What the window actually renders, and whether the values are sane.
      const pinfo = await psend('Runtime.evaluate', {
        expression: `JSON.stringify({
          size: [innerWidth, innerHeight],
          text: (document.body.innerText || '').replace(/\\s+/g, ' ').trim(),
          lines: [...document.querySelectorAll('.ln')].map((e) => [e.className, e.textContent.trim()]),
          buttons: document.querySelectorAll('[data-c]').length,
          icons: [...document.querySelectorAll('.i')].map((e) => e.getAttribute('data-icon')),
          cover: (document.querySelector('.cover') || {}).currentSrc || '',
          fill: (document.querySelector('.fill') || {}).style?.width || '',
          bad: /undefined|NaN|null/.test(document.body.innerText || '')
        })`,
        returnByValue: true,
      });
      console.log('PIP: ' + (pinfo?.result?.value || ''));
      const pbuf = await psend('Page.captureScreenshot', { format: 'png' });
      if (pbuf?.data) {
        fs.writeFileSync(process.env.CDP_PIP_SHOT, Buffer.from(pbuf.data, 'base64'));
        console.log('PIP SHOT: ' + process.env.CDP_PIP_SHOT);
      }
      pws.close();
    }
  }

  console.log(logs.length ? logs.join('\n') : '(no console output)');
  ws.close();
  chrome.kill();
  process.exit(0);
})().catch((e) => {
  console.error('probe failed:', e.message);
  chrome.kill();
  process.exit(1);
});
