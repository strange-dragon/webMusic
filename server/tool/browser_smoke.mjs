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
    assert.equal(canvasKitLoads.length > 0, true, 'local CanvasKit must load');
    assert.deepEqual(badAssets, [], 'browser must not receive failed app assets');
    assert.deepEqual(pageErrors, [], 'browser must not raise uncaught page errors');

    console.log('  browser version: ' + browser.version());
    console.log('  PASS app boot, local CanvasKit, authenticated session, PiP preview');
    console.log('  capabilities: ' + JSON.stringify(capabilities));
    await context.close();
  } finally {
    await browser.close();
  }
}

console.log('\nAll Chromium and Firefox browser smoke tests passed.');
