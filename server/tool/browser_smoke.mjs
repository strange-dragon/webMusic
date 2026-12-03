#!/usr/bin/env node
// Headless browser smoke tests for the supported browser targets.
// Usage: YPM_TEST_ADMIN_PASSWORD=... node server/tool/browser_smoke.mjs [baseUrl]

import assert from 'node:assert/strict';
import { chromium, firefox } from 'playwright';

const baseUrl = new URL(process.argv[2] || 'http://127.0.0.1:18080').origin;
const password = process.env.YPM_TEST_ADMIN_PASSWORD;
if (!password) {
  throw new Error('YPM_TEST_ADMIN_PASSWORD is required');
}

const targets = [
  { name: 'Chrome for Testing', type: chromium },
  { name: 'Firefox', type: firefox },
];

for (const target of targets) {
  console.log('\n' + target.name);
  const browser = await target.type.launch({ headless: true });
  try {
    const context = await browser.newContext({
      viewport: { width: 1440, height: 900 },
      deviceScaleFactor: 1,
    });
    const page = await context.newPage();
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

    // Exercise the same HTMLMediaElement -> MediaElementSource -> GainNode
    // graph used by the web player, with a generated silent WAV fixture.
    await page.evaluate(() => {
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

      const button = document.createElement('button');
      button.id = 'webmusic-audio-test';
      button.textContent = 'Play audio fixture';
      button.style.cssText =
        'position:fixed;top:8px;left:8px;z-index:2147483647';
      const test = { audio, context: null, gain: null, url, button };
      window.__webMusicAudioTest = test;

      // Match AudioEngine.init(): create/resume the shared context in the
      // capture phase, before Flutter's click handler or async work runs.
      const prime = () => {
        if (!test.context) {
          test.context = new AudioContext();
          const source = test.context.createMediaElementSource(audio);
          test.gain = test.context.createGain();
          test.gain.gain.value = 0;
          source.connect(test.gain);
          test.gain.connect(test.context.destination);
        }
        if (test.context.state !== 'running') {
          void test.context.resume();
        }
      };
      window.addEventListener('pointerdown', prime, true);
      window.addEventListener('keydown', prime, true);
      button.addEventListener('click', async () => {
        try {
          button.dataset.state = 'resuming';
          prime();
          await test.context.resume();
          button.dataset.state = 'resumed';
          await audio.play();
          button.dataset.state = 'playing';
        } catch (error) {
          button.dataset.state = 'error';
          button.dataset.error = String(error);
        }
      });
      audio.addEventListener('playing', () => {
        button.dataset.playEvent = 'playing';
      });
      audio.addEventListener('timeupdate', () => {
        button.dataset.time = String(audio.currentTime);
      });
      audio.addEventListener('ended', () => {
        button.dataset.state = 'ended';
      }, { once: true });
      document.body.append(button, audio);
    });
    await page.click('#webmusic-audio-test');
    try {
      await page.waitForFunction(
        () => {
          const test = window.__webMusicAudioTest;
          return ['ended', 'error'].includes(test.button.dataset.state) ||
            !!test.audio.error;
        },
        null,
        { timeout: 10000 },
      );
    } catch (_) {
      // Collect media element and AudioContext state below for browser-specific diagnostics.
    }
    const audioResult = await page.evaluate(async () => {
      const { audio, context, gain, url, button } = window.__webMusicAudioTest;
      const result = {
        state: button.dataset.state,
        error: button.dataset.error || audio.error?.message || null,
        mediaErrorCode: audio.error?.code ?? null,
        readyState: audio.readyState,
        paused: audio.paused,
        ended: audio.ended,
        currentTime: audio.currentTime,
        duration: audio.duration,
        contextState: context?.state ?? null,
        playEvent: button.dataset.playEvent || null,
        lastTimeUpdate: button.dataset.time || null,
        gain: gain?.gain.value ?? null,
      };
      await context.close();
      URL.revokeObjectURL(url);
      return result;
    });
    assert.equal(
      audioResult.state,
      'ended',
      'WAV fixture must finish playing: ' + JSON.stringify(audioResult),
    );
    assert.equal(audioResult.ended, true, 'WAV fixture must finish playing');
    assert.ok(audioResult.currentTime > 0, 'audio time must advance');
    assert.equal(audioResult.gain, 0, 'test audio must remain silent');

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

    console.log('  browser version: ' + browser.version());
    console.log('  PASS app boot, authentication, PiP, Web Audio playback, Media Session');
    console.log('  capabilities: ' + JSON.stringify(capabilities));
    await context.close();
  } finally {
    await browser.close();
  }
}

console.log('\nAll Chromium and Firefox browser smoke tests passed.');
