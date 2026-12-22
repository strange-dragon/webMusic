#!/usr/bin/env node
// Headless browser smoke tests for the supported browser targets.
// Usage: YPM_TEST_ADMIN_PASSWORD=... node server/tool/browser_smoke.mjs [baseUrl]

import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { chromium, firefox } from 'playwright';

const baseUrl = new URL(process.argv[2] || 'http://127.0.0.1:18080').origin;
const password = process.env.YPM_TEST_ADMIN_PASSWORD;
if (!password) {
  throw new Error('YPM_TEST_ADMIN_PASSWORD is required');
}

const targets = [
  { name: 'Chrome for Testing', type: chromium },
  // Remote backend commands are autoplay, not a direct media click. Test
  // real Firefox decoding/renderer behavior with autoplay allowed in this
  // disposable profile only; Firefox's default can block that same request.
  { name: 'Firefox', type: firefox, launch: { firefoxUserPrefs: { 'media.autoplay.default': 0 } } },
];

for (const target of targets) {
  console.log('\n' + target.name);
  const browser = await target.type.launch({ headless: true, ...target.launch });
  if (target.launch) console.log('  isolated test profile: autoplay allowed');
  try {
    const context = await browser.newContext({
      viewport: { width: 1440, height: 900 },
      deviceScaleFactor: 1,
    });
    if (target.type === chromium && process.env.YPM_TEST_RENDERER_JS) {
      const regression = await context.newPage();
      try {
        await regression.goto('about:blank');
        await regression.addScriptTag({ path: process.env.YPM_TEST_RENDERER_JS });
        await regression.waitForFunction(() => ['PASS', 'FAIL'].includes(document.title),
          null, { timeout: 30000 });
        assert.equal(await regression.title(), 'PASS', await regression.locator('body').innerText());
        console.log('  PASS renderer generation and shared AudioContext races');
      } finally {
        await regression.close();
      }
    }
    const page = await context.newPage();
    // The actual player uses detached media elements; collect only state
    // diagnostics (never media URLs) to distinguish decode, output-clock,
    // autoplay and application projection failures.
    await page.addInitScript(() => {
      const entries = [];
      const create = AudioContext.prototype.createMediaElementSource;
      AudioContext.prototype.createMediaElementSource = function (element) {
        const node = create.call(this, element);
        entries.push({ element, context: this });
        if (entries.length > 8) entries.shift();
        return node;
      };
      window.__webMusicAudioDiagnostics = () => ({
        visibility: document.visibilityState,
        userActivation: navigator.userActivation?.hasBeenActive ?? null,
        elements: entries.filter(({ element }) => !element.src.startsWith('blob:')).map(({element, context}) => ({
          contextState: context.state, contextTime: context.currentTime,
          paused: element.paused, ended: element.ended, currentTime: element.currentTime,
          readyState: element.readyState, networkState: element.networkState,
          errorCode: element.error?.code ?? null,
          duration: Number.isFinite(element.duration) ? element.duration : null,
          seekableRanges: element.seekable.length,
        })),
      });
    });
    const pageErrors = [];
    const badAssets = [];
    const canvasKitLoads = [];

    page.on('pageerror', (error) => pageErrors.push(error.message));
    page.on('response', (response) => {
      const url = response.url();
      if (url.startsWith(baseUrl) && response.status() >= 400 &&
          !url.includes('/api/me')) {
        badAssets.push(`${response.status()} ${url}`);
      }
      if (url.includes('/canvaskit/') && response.ok()) {
        canvasKitLoads.push(url);
      }
    });

    const health = await page.request.get(baseUrl + '/api/health');
    assert.equal(health.status(), 200, 'health endpoint must respond');
    assert.equal((await health.json()).ok, true);

    await page.goto(baseUrl + '/', { waitUntil: 'domcontentloaded' });
    await page.waitForFunction(
      () => !!document.querySelector('flutter-view') && !!window.ypmPip,
      null,
      { timeout: 60000 },
    );
    assert.equal(await page.title(), 'webMusic', 'sign-in tab title');
    const favicon = page.locator('link[rel="icon"]');
    const iconUrl = await favicon.evaluate((link) => link.href);
    const icon = await page.request.get(iconUrl);
    assert.equal(icon.status(), 200, 'tab icon must be served');
    assert.match(icon.headers()['content-type'] || '', /^image\/png\b/);
    const iconBytes = await icon.body();
    assert.deepEqual([iconBytes.readUInt32BE(16), iconBytes.readUInt32BE(20)],
      [32, 32], 'tab icon dimensions');
    const manifestUrl = await page.locator('link[rel="manifest"]').evaluate((link) => link.href);
    const manifest = await (await page.request.get(manifestUrl)).json();
    assert.equal(manifest.name, 'webMusic', 'installed web app name');
    assert.equal(manifest.short_name, 'webMusic', 'installed web app short name');

    const unauthenticated = await page.evaluate(async () => {
      const response = await fetch('/api/me');
      return response.status;
    });
    assert.equal(unauthenticated, 401, 'fresh browser context must be signed out');

    const login = await page.evaluate(async (adminPassword) => {
      const response = await fetch('/api/login', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ name: 'admin', password: adminPassword }),
      });
      return { status: response.status, body: await response.json() };
    }, password);
    assert.equal(login.status, 200, 'admin login must work in the browser');
    assert.equal(login.body.user?.isAdmin, true);

    const session = await page.evaluate(async () => {
      const response = await fetch('/api/me');
      return { status: response.status, body: await response.json() };
    });
    assert.equal(session.status, 200, 'session cookie must persist in the browser');
    assert.equal(session.body.user?.name, 'admin');

    // Verify the runner's live audio device and HTTP stream independently of
    // the application. OfflineAudioContext alone cannot detect a missing
    // audio sink. The temporary page is closed before the real renderer test.
    const preflight = await context.newPage();
    try {
      await preflight.goto(baseUrl + '/api/health', { waitUntil: 'domcontentloaded' });
      await preflight.bringToFront();
      await preflight.mouse.click(12, 12);
      const clock = await preflight.evaluate(async () => {
        const url = '/api/stream/local/' + encodeURIComponent('/music/Authority Fixture A.wav');
        const bounded = (promise, label) => Promise.race([
          promise, new Promise((_, reject) => setTimeout(() => reject(new Error(label)), 7000)),
        ]);
        const progress = (element, label) => bounded(new Promise(resolve => {
          const timer = setInterval(() => {
            if (element.currentTime > 0.08) { clearInterval(timer); resolve(); }
          }, 25);
          setTimeout(() => clearInterval(timer), 6900);
        }), label);
        const direct = document.createElement('audio');
        direct.src = url;
        try {
          await bounded(direct.play(), 'direct native audio play did not resolve');
          await progress(direct, 'direct native audio clock did not progress');
        } catch (error) {
          throw new Error(JSON.stringify({ phase: 'native', error: String(error),
            ready: direct.readyState, paused: direct.paused, errorCode: direct.error?.code,
            position: direct.currentTime }));
        } finally {
          direct.pause(); direct.removeAttribute('src'); direct.load();
        }
        const context = new AudioContext();
        const element = document.createElement('audio');
        element.src = url;
        const source = context.createMediaElementSource(element);
        const analyser = context.createAnalyser();
        const gain = context.createGain();
        gain.gain.value = 0;
        source.connect(analyser);
        analyser.connect(gain);
        gain.connect(context.destination);
        try {
          await bounded(context.resume(), 'live AudioContext did not resume');
          const start = context.currentTime;
          await bounded(element.play(), 'WebAudio-routed media play did not resolve');
          await progress(element, 'routed audio clock did not progress');
          const samples = new Float32Array(analyser.fftSize);
          analyser.getFloatTimeDomainData(samples);
          const peak = samples.reduce((p, x) => Math.max(p, Math.abs(x)), 0);
          return { contextTime: context.currentTime - start, mediaTime: element.currentTime, peak };
        } catch (error) {
          throw new Error(JSON.stringify({ phase: 'webaudio', error: String(error),
            contextState: context.state, contextTime: context.currentTime,
            ready: element.readyState, paused: element.paused, errorCode: element.error?.code,
            position: element.currentTime }));
        } finally {
          element.pause(); element.removeAttribute('src'); element.load(); await context.close();
        }
      });
      assert.ok(clock.contextTime > 0 && clock.mediaTime > 0.08 && clock.peak > 0,
        'live browser audio clock and waveform must progress: ' + JSON.stringify(clock));
      console.log('  PASS real native/WebAudio output against isolated runner audio sink');
    } finally {
      await preflight.close();
      await page.bringToFront();
    }

    // The preview exercises the same mini-player DOM and rendering path in
    // both engines without requiring a real OS-level PiP window.
    await page.goto(baseUrl + '/?pipPreview=1', { waitUntil: 'domcontentloaded' });
    try {
      await page.waitForFunction(
        () => {
          const frame = document.querySelector('iframe[title="mini player preview"]');
          return !!frame?.contentDocument?.querySelector('.title');
        },
        null,
        { timeout: 15000 },
      );
    } catch (error) {
      const diagnostic = await page.evaluate(() => {
        const frame = document.querySelector('iframe[title="mini player preview"]');
        const doc = frame?.contentDocument;
        return {
          frameExists: !!frame,
          documentExists: !!doc,
          readyState: doc?.readyState,
          hasHead: !!doc?.head,
          hasBody: !!doc?.body,
          body: doc?.body?.innerHTML.slice(0, 1200) ?? null,
          html: doc?.documentElement?.outerHTML.slice(0, 1600) ?? null,
        };
      });
      console.error('PiP preview diagnostic:', JSON.stringify({
        diagnostic,
        pageErrors,
      }));
      throw error;
    }
    assert.equal(await page.title(), 'webMusic', 'signed-in player tab title');
    const miniBrand = await page.locator('iframe[title="mini player preview"]').evaluate((frame) => ({
      title: frame.contentDocument.title,
      icon: frame.contentDocument.querySelector('link[rel="icon"]')?.href,
    }));
    assert.equal(miniBrand.title, 'webMusic', 'idle mini-player window title');
    assert.equal(miniBrand.icon, iconUrl, 'mini-player window icon');
    const preview = page.frameLocator('iframe[title="mini player preview"]');
    for (const selector of [
      '.title',
      '.artist',
      '.lrc .ln.cur',
      '.bar',
      '[data-c="prev"]',
      '[data-c="toggle"]',
      '[data-c="next"]',
      '[data-c="mute"]',
    ]) {
      assert.equal(
        await preview.locator(selector).count(),
        1,
        `PiP preview must render ${selector}`,
      );
    }

    const capabilities = await page.evaluate(() => ({
      audioContext: typeof window.AudioContext === 'function',
      mediaSession: !!navigator.mediaSession,
      documentPip: !!(
        window.documentPictureInPicture &&
        typeof window.documentPictureInPicture.requestWindow === 'function'
      ),
      pipBridge: typeof window.ypmPip?.available === 'function',
    }));
    assert.equal(capabilities.audioContext, true, 'Web Audio must be available');
    assert.equal(capabilities.pipBridge, true, 'mini-player bridge must load');

    // Decode a generated WAV and run it through the Web Audio graph used by
    // the player. Offline rendering avoids requiring an audio output device in CI.
    const audioResult = await page.evaluate(async () => {
      const sampleRate = 22050;
      const frames = Math.floor(sampleRate * 0.3);
      const buffer = new ArrayBuffer(44 + frames * 2);
      const view = new DataView(buffer);
      const write = (offset, value) => {
        for (let i = 0; i < value.length; i++) {
          view.setUint8(offset + i, value.charCodeAt(i));
        }
      };
      write(0, 'RIFF');
      view.setUint32(4, 36 + frames * 2, true);
      write(8, 'WAVE');
      write(12, 'fmt ');
      view.setUint32(16, 16, true);
      view.setUint16(20, 1, true);
      view.setUint16(22, 1, true);
      view.setUint32(24, sampleRate, true);
      view.setUint32(28, sampleRate * 2, true);
      view.setUint16(32, 2, true);
      view.setUint16(34, 16, true);
      write(36, 'data');
      view.setUint32(40, frames * 2, true);
      for (let i = 0; i < frames; i++) {
        view.setInt16(
          44 + i * 2,
          Math.round(Math.sin((2 * Math.PI * 440 * i) / sampleRate) * 5000),
          true,
        );
      }

      const url = URL.createObjectURL(new Blob([buffer], { type: 'audio/wav' }));
      const audio = document.createElement('audio');
      audio.preload = 'auto';
      audio.crossOrigin = 'anonymous';
      audio.src = url;

      const context = new AudioContext();
      const decoded = await context.decodeAudioData(buffer.slice(0));
      const mediaSource = context.createMediaElementSource(audio);
      const gain = context.createGain();
      gain.gain.value = 0;
      mediaSource.connect(gain);
      gain.connect(context.destination);

      const offline = new OfflineAudioContext(1, frames, sampleRate);
      const source = offline.createBufferSource();
      source.buffer = decoded;
      const offlineGain = offline.createGain();
      offlineGain.gain.value = 0.25;
      source.connect(offlineGain);
      offlineGain.connect(offline.destination);
      source.start(0);
      const rendered = await offline.startRendering();
      const samples = rendered.getChannelData(0);
      let peak = 0;
      for (let i = 0; i < samples.length; i++) {
        peak = Math.max(peak, Math.abs(samples[i]));
      }

      const result = {
        canPlayType: audio.canPlayType('audio/wav'),
        decodedFrames: decoded.length,
        decodedDuration: decoded.duration,
        decodedSampleRate: decoded.sampleRate,
        renderedFrames: rendered.length,
        peak,
        gain: gain.gain.value,
        contextState: context.state,
      };
      await context.close();
      URL.revokeObjectURL(url);
      return result;
    });
    assert.ok(
      ['maybe', 'probably'].includes(audioResult.canPlayType),
      'browser must recognize WAV audio',
    );
    assert.ok(audioResult.decodedSampleRate > 0);
    assert.ok(audioResult.decodedFrames > 0);
    assert.equal(audioResult.renderedFrames, 6615);
    assert.ok(audioResult.decodedDuration > 0);
    assert.ok(audioResult.peak > 0, 'offline Web Audio graph must render samples');
    assert.equal(audioResult.gain, 0, 'media element graph remains silent');

    const mediaSessionResult = await page.evaluate(() => {
      if (!navigator.mediaSession || typeof MediaMetadata !== 'function') {
        return null;
      }
      const session = navigator.mediaSession;
      session.metadata = new MediaMetadata({
        title: 'webMusic browser test',
        artist: 'CI',
        album: 'Compatibility',
      });
      session.playbackState = 'playing';
      session.setActionHandler('play', () => {});
      session.setActionHandler('pause', () => {});
      const result = {
        title: session.metadata?.title,
        playbackState: session.playbackState,
      };
      session.setActionHandler('play', null);
      session.setActionHandler('pause', null);
      session.metadata = null;
      session.playbackState = 'none';
      return result;
    });
    assert.deepEqual(mediaSessionResult, {
      title: 'webMusic browser test',
      playbackState: 'playing',
    }, 'Media Session metadata and action handlers must be writable');

    assert.equal(canvasKitLoads.length > 0, true, 'local CanvasKit must load');
    assert.deepEqual(badAssets, [], 'browser must not receive failed app assets');
    assert.deepEqual(pageErrors, [], 'browser must not raise uncaught page errors');

    // Two tabs in one authenticated browser represent the same registered
    // device, but only the tab that owns the page lease may poll commands.
    const ownsHeartbeat = (tab, ownsLease) => tab.waitForResponse(async (response) => {
      const path = new URL(response.url()).pathname;
      if (!path.match(/^\/api\/v1\/playback\/devices\/[^/]+\/heartbeat$/) || !response.ok()) {
        return false;
      }
      return (await response.json()).session?.ownsLease === ownsLease;
    }, { timeout: 45000 });
    const owner = await ownsHeartbeat(page, true);
    const { ['x-ypm-account']: playbackAccount } = await owner.request().allHeaders();
    const headers = { 'x-ypm-account': playbackAccount };
    const getSession = async () => {
      const r = await page.request.get(baseUrl + '/api/v1/playback/session', { headers });
      assert.equal(r.status(), 200);
      return (await r.json()).session;
    };
    const waitSession = async (predicate, label, timeout = 35000) => {
      const deadline = Date.now() + timeout;
      let result;
      while (Date.now() < deadline) {
        result = await getSession();
        if (predicate(result)) return result;
        await new Promise(resolve => setTimeout(resolve, 300));
      }
      const diagnostics = await page.evaluate(() => window.__webMusicAudioDiagnostics?.() ?? null);
      assert.fail(label + ': ' + JSON.stringify({ session: result, audio: diagnostics }));
    };
    const activated = await waitSession(s => s.authorityVersion === 2,
      'active browser negotiated backend control');
    // User gesture enables the actual page audio renderer. Seed the queue via the
    // same account API used by non-browser clients, rather than mutating the UI.
    await page.bringToFront();
    await page.mouse.click(5, 5);
    const scanDeadline = Date.now() + 30000;
    let tracks = [];
    while (Date.now() < scanDeadline) {
      const r = await page.request.get(baseUrl + '/api/v1/library/search?q=Authority%20Fixture&kind=tracks',
        { headers });
      assert.equal(r.status(), 200);
      tracks = (await r.json()).tracks.filter(t => t.source === 'local' &&
        /Authority Fixture [AB]/.test(t.name)).sort((a, b) => a.name.localeCompare(b.name));
      if (tracks.length === 2) break;
      await new Promise(resolve => setTimeout(resolve, 500));
    }
    assert.equal(tracks.length, 2, 'synthetic audio files must be indexed');
    assert.ok(tracks.every(t => t.duration > 10000), 'fixtures have playable duration');
    const seeded = await page.request.post(baseUrl + '/api/v1/playback/authority/intent', {
      headers,
      data: {
        intentId: randomUUID(), expectedRevision: activated.revision,
        action: 'replaceQueue', payload: { tracks, start: 0, shuffled: false },
      },
    });
    assert.equal(seeded.status(), 200, 'same-account API controls the canonical queue: ' + await seeded.text());
    await waitSession(s => s.snapshot.index === 0 &&
      s.snapshot.tracks[0]?.id === tracks[0].id && s.snapshot.playing &&
      s.observedPlaying === true && s.snapshot.positionMs > 0,
      'actual browser observes first song playback');
    // An existing mini-player event must round-trip through the backend, not
    // implement a competing queue reducer in the UI.
    const nextIntent = page.waitForResponse(response =>
      response.ok() && response.url().endsWith('/api/v1/playback/authority/intent') &&
      response.request().postDataJSON()?.action === 'next');
    await preview.locator('[data-c="next"]').click();
    await nextIntent;
    await waitSession(s => s.snapshot.index === 1 &&
      s.snapshot.tracks[1]?.id === tracks[1].id && s.observedPlaying === true,
      'mini-player next changed the canonical index and renderer');
    const pauseIntent = page.waitForResponse(response =>
      response.ok() && response.url().endsWith('/api/v1/playback/authority/intent') &&
      ['pause', 'togglePlay'].includes(response.request().postDataJSON()?.action));
    await preview.locator('[data-c="toggle"]').click();
    await pauseIntent;
    await waitSession(s => !s.snapshot.playing && s.observedPlaying === false,
      'pause from mini-player observed by backend');

    // Exercise the real application's on-demand compatibility path. The
    // original input is integer 24-bit/48 kHz AIFF. Browsers that decode it
    // natively should keep that original stream; those that cannot must use
    // the server's lossless fallback and report actual renderer progress.
    const searched = await page.request.get(baseUrl +
      '/api/v1/library/search?q=Compatibility%20Fixture&kind=tracks', { headers });
    assert.equal(searched.status(), 200);
    const compatTrack = (await searched.json()).tracks.find(t =>
      t.source === 'local' && t.name === 'Compatibility Fixture');
    assert.ok(compatTrack, 'AIFF compatibility fixture indexed');
    const streamPath = '/api/stream/local/' + encodeURIComponent(compatTrack.id);
    const sourceRequests = [];
    page.on('request', request => {
      const url = new URL(request.url());
      if (request.method() === 'GET' &&
          decodeURIComponent(url.pathname) === decodeURIComponent(streamPath)) {
        sourceRequests.push(url.searchParams.get('compat') || 'original');
      }
    });
    const compatStart = await getSession();
    const queuedCompat = await page.request.post(baseUrl + '/api/v1/playback/authority/intent', {
      headers,
      data: { intentId: randomUUID(), expectedRevision: compatStart.revision,
        action: 'replaceQueue', payload: { tracks: [compatTrack], start: 0, shuffled: false } },
    });
    assert.equal(queuedCompat.status(), 200, 'queue actual AIFF: ' + await queuedCompat.text());
    await waitSession(s => s.snapshot.tracks[0]?.id === compatTrack.id &&
      s.snapshot.playing && s.observedPlaying === true && s.snapshot.positionMs > 0,
      'actual browser renders the AIFF source or its lossless compatibility result', 60000);
    assert.ok(sourceRequests.includes('original'), 'original source is tried first');
    // Browser builds and operating systems differ; actual successful output
    // decides whether native playback was sufficient, not canPlayType alone.
    console.log('  AIFF playback path: ' +
      (sourceRequests.includes('lossless') ? 'lossless fallback' : 'native'));
    const capability = await page.request.head(baseUrl + streamPath, { headers });
    assert.equal(capability.headers()['x-webmusic-compatibility'], 'lossless');
    const ranged = await page.request.get(baseUrl + streamPath + '?compat=lossless&profiles=flac', {
      headers: { ...headers, Range: 'bytes=0-31' },
    });
    assert.equal(ranged.status(), 206, 'compatibility output is seekable');
    assert.match(ranged.headers()['content-type'] || '', /^audio\/flac\b/);
    assert.equal((await ranged.body()).subarray(0, 4).toString('ascii'), 'fLaC');
    console.log('  PASS actual AIFF audio output, lossless FLAC and Range');

    const otherTab = await context.newPage();
    let passivePolls = 0;
    otherTab.on('request', (request) => {
      if (/\/playback\/devices\/[^/]+\/commands$/.test(new URL(request.url()).pathname)) {
        passivePolls++;
      }
    });
    const passiveHeartbeat = ownsHeartbeat(otherTab, false);
    await otherTab.goto(baseUrl + '/', { waitUntil: 'domcontentloaded' });
    const passive = await passiveHeartbeat;
    assert.equal(new URL(owner.url()).pathname, new URL(passive.url()).pathname,
      'tabs must share the registered browser device');
    const { ['x-ypm-playback-instance']: ownerId, ['x-ypm-account']: account } =
      await owner.request().allHeaders();
    const otherId = (await passive.request().allHeaders())['x-ypm-playback-instance'];
    assert.ok(ownerId && otherId, 'each page must present a lease instance');
    assert.notEqual(ownerId, otherId, 'page instances are distinct');
    await page.waitForResponse((response) =>
      response.ok() && /\/playback\/devices\/[^/]+\/commands$/.test(new URL(response.url()).pathname)
    );
    assert.equal(passivePolls, 0, 'passive page must not consume commands');

    // The backend deliberately persists queues after renderer release. Clear
    // our synthetic queue through the same authenticated API and wait for the
    // owner to render the empty projection before the next engine starts.
    const beforeCleanup = await getSession();
    const cleanup = await page.request.post(baseUrl + '/api/v1/playback/authority/intent', {
      headers,
      data: { intentId: randomUUID(), expectedRevision: beforeCleanup.revision,
        action: 'clearQueue', payload: {} },
    });
    assert.equal(cleanup.status(), 200, 'clear browser test fixture queue: ' + await cleanup.text());
    await waitSession(s => !s.snapshot.playing && s.snapshot.tracks.length === 0,
      'backend persisted an empty queue');
    await page.waitForFunction(() =>
      document.querySelector('iframe[title="mini player preview"]')?.contentDocument?.title === 'webMusic',
      null, { timeout: 30000 });
    assert.equal(passivePolls, 0, 'passive page cannot consume the cleanup command');

    // Release only after both pages are gone, so the next browser engine can
    // claim without waiting for the previous engine's lease to expire.
    await otherTab.close();
    await page.close();
    const releaseUrl = new URL(owner.url());
    releaseUrl.pathname = releaseUrl.pathname.replace(/heartbeat$/, 'release');
    releaseUrl.search = '';
    const released = await context.request.post(releaseUrl.toString(), {
      headers: { 'x-ypm-account': account, 'x-ypm-playback-instance': ownerId },
    });
    assert.equal(released.status(), 200, 'release the browser test lease');

    console.log('  browser version: ' + browser.version());
    console.log('  PASS app boot, authentication, PiP, WAV decoding, Web Audio graph, Media Session, backend playback authority, two-tab lease');
    console.log('  capabilities: ' + JSON.stringify(capabilities));
    await context.close();
  } finally {
    await browser.close();
  }
}

console.log('\nAll Chromium and Firefox browser smoke tests passed.');
