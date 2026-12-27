#!/usr/bin/env node
// Tries a built documentation site in Chromium, served below its real path prefix.
//
//   node Scripts/Docs/browser-check.js SITE SCREENSHOTS
//
// Needs `playwright` or `playwright-core` on NODE_PATH; BROWSER_CHANNEL=chrome uses an installed Chrome.
// Covers the editor features, copying, keyboard use and overflow at 375 px and on a desktop in light and dark,
// the page without JavaScript, and both modules: reload of a detail page, search and source link.
// Adapted from Scripts/Docs/browser-check.js of Swift Content Collections (Apache-2.0).
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
let playwright;
try { playwright = require('playwright-core'); } catch { playwright = require('playwright'); }

const [site, shots] = process.argv.slice(2);
const info = JSON.parse(fs.readFileSync(path.join(site, 'build-info.json'), 'utf8'));
const port = 8000 + (process.pid % 1000);
const base = `http://127.0.0.1:${port}${info.pathPrefix}`;
const features = ['completions', 'hover', 'fixes', 'outline', 'sync'];
const details = { SwiftTypst: 'typstcompiler', SwiftTypstUniverse: 'typstuniverse' };
const passed = message => console.log(`ok  ${message}`);

async function open(browser, options, url) {
  const context = await browser.newContext({ deviceScaleFactor: 2, permissions: ['clipboard-read', 'clipboard-write'], ...options });
  const page = await context.newPage();
  page.problems = [];
  page.on('pageerror', error => page.problems.push(String(error)));
  page.on('response', response => { if (response.status() >= 400) page.problems.push(`${response.status()} ${response.url()}`); });
  await page.goto(url, { waitUntil: 'networkidle' });
  return page;
}

const overflow = page => page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);

async function expectFeature(page, name) {
  for (const other of features) {
    assert.equal(await page.locator(`#${other}`).isVisible(), other === name, `panel ${other}`);
    assert.equal(await page.locator(`#tab-${other}`).getAttribute('aria-selected'), String(other === name));
  }
  assert.ok(await page.locator(`#${name} .facts-table tr`).count() > 0, `${name} shows no answer`);
}

async function landing(browser, width, colorScheme) {
  const name = `${width}-${colorScheme}`;
  const height = width < 600 ? 812 : 900;
  const page = await open(browser, { viewport: { width, height }, colorScheme }, base);
  assert.equal(await overflow(page), 0, `${name}: the page scrolls sideways`);
  if (width < 600) {
    // The narrowest phones, and a reader whose fonts run wide.
    await page.setViewportSize({ width: 320, height });
    assert.equal(await overflow(page), 0, 'the page scrolls sideways at 320 px');
    await page.evaluate(() => document.documentElement.style.setProperty('--font', 'Verdana, "DejaVu Sans"'));
    assert.equal(await overflow(page), 0, 'the page scrolls sideways at 320 px in a wide font');
    await page.evaluate(() => document.documentElement.style.removeProperty('--font'));
    await page.setViewportSize({ width, height });
  }
  await page.screenshot({ path: path.join(shots, `landing-${name}.png`) });

  await expectFeature(page, features[0]);
  for (const feature of [...features.slice(1), features[0]]) {
    await page.locator(`#tab-${feature}`).click();
    await expectFeature(page, feature);
    assert.equal(await overflow(page), 0, `${name}: ${feature} scrolls sideways`);
    await page.locator(`#${feature}`).screenshot({ path: path.join(shots, `${feature}-${name}.png`) });
  }
  await page.keyboard.press('ArrowRight');
  await expectFeature(page, 'hover');
  assert.equal(await page.evaluate(() => document.activeElement.id), 'tab-hover');
  assert.equal(new URL(page.url()).hash, '#hover');
  await page.keyboard.press('End');
  await expectFeature(page, 'sync');
  await page.keyboard.press('ArrowRight');
  await expectFeature(page, 'completions');

  const buttons = page.locator('button.copy');
  let copied = 0;
  for (let i = 0; i < await buttons.count(); i++) {
    const button = buttons.nth(i);
    if (!await button.isVisible()) continue;
    await button.focus();
    await page.keyboard.press('Enter');
    const text = await page.locator(`#${await button.getAttribute('data-copy')}`).evaluate(node => node.textContent);
    await page.waitForFunction(expected => navigator.clipboard.readText().then(now => now === expected), text);
    copied += 1;
  }
  assert.ok(copied >= 8, `only ${copied} copy buttons`);

  const toggle = page.locator('.nav-toggle');
  if (await toggle.isVisible()) {
    await toggle.focus();
    await page.keyboard.press('Enter');
    assert.equal(await toggle.getAttribute('aria-expanded'), 'true');
    assert.equal(await page.evaluate(() => document.activeElement.textContent), 'Get started');
    await page.keyboard.press('Escape');
    assert.equal(await toggle.getAttribute('aria-expanded'), 'false');
  }

  const images = page.locator('main img');
  for (let i = 0; i < await images.count(); i++) {
    await images.nth(i).evaluate(async image => { image.loading = 'eager'; await image.decode().catch(() => {}); });
    assert.ok(await images.nth(i).evaluate(image => image.naturalWidth > 0), `image ${i} is not drawn`);
  }
  await page.evaluate(() => scrollTo(0, 0));
  await page.screenshot({ path: path.join(shots, `page-${name}.png`), fullPage: true });
  assert.deepEqual(page.problems, []);
  await page.context().close();
  passed(`landing page ${name}: five editor features, ${copied} copy buttons, keyboard, images, no sideways scrolling`);
}

async function module(browser, name, width, colorScheme) {
  const route = `${base}${info.modules[name].route}`;
  const page = await open(browser, { viewport: { width, height: 900 }, colorScheme }, route);
  await page.locator('h1', { hasText: name }).waitFor();
  assert.ok((await page.locator('.typst-bar').first().innerText()).includes(`Documentation for ${info.version}`));
  assert.equal(await overflow(page), 0, `${name} scrolls sideways`);

  await page.goto(`${route}${details[name]}/`, { waitUntil: 'networkidle' });
  await page.reload({ waitUntil: 'networkidle' });
  const heading = page.locator('h1');
  await heading.waitFor();
  assert.equal((await heading.innerText()).replace(/\s|\u200b/g, '').toLowerCase(), details[name]);
  assert.ok(await page.locator(`a[href*="/blob/${info.commit}/Sources/${name}/"]`).count() > 0, `${name}: no link to the source`);
  if (width > 1000) {
    await page.locator('.navigator input').first().fill(details[name]);
    await page.locator('.navigator .leaf-link', { hasText: new RegExp(details[name], 'i') }).first().waitFor();
  }
  await page.screenshot({ path: path.join(shots, `docc-${name}-${width}-${colorScheme}.png`) });
  assert.deepEqual(page.problems, []);
  await page.context().close();
  passed(`${name} at ${width} px in ${colorScheme}: detail page reloaded, source link${width > 1000 ? ', search' : ''}`);
}

async function linksAndNoScript(browser) {
  const page = await open(browser, { viewport: { width: 375, height: 812 }, javaScriptEnabled: false }, base);
  for (const feature of features) assert.ok(await page.locator(`#${feature}`).isVisible(), feature);
  assert.equal(await page.locator('button.copy:visible').count(), 0);
  await page.context().close();
  const linked = await open(browser, { viewport: { width: 1280, height: 900 } }, `${base}#fixes`);
  await expectFeature(linked, 'fixes');
  await linked.locator('.abilities a[href="#sync"]').click();
  // The page changes the panel on `hashchange`, which the browser sends after the click has returned.
  await linked.locator('#sync').waitFor();
  await expectFeature(linked, 'sync');
  const missing = await linked.request.get(`${base}no/such/page`);
  assert.equal(missing.status(), 404);
  assert.match(await missing.text(), /Page not found/);
  await linked.context().close();
  passed('without JavaScript every panel is visible; links open their editor feature; 404 page');
}

(async () => {
  fs.mkdirSync(shots, { recursive: true });
  const server = spawn('python3', [path.join(__dirname, 'serve.py'), site, '--port', String(port)], { stdio: ['ignore', 'ignore', 'inherit'] });
  let browser;
  try {
    for (let i = 0; ; i++) {
      try { await fetch(base); break; } catch (error) { if (i > 50) throw error; await new Promise(r => setTimeout(r, 100)); }
    }
    browser = await playwright.chromium.launch(process.env.BROWSER_CHANNEL ? { channel: process.env.BROWSER_CHANNEL } : {});
    for (const width of [375, 1280]) for (const scheme of ['light', 'dark']) await landing(browser, width, scheme);
    await linksAndNoScript(browser);
    assert.deepEqual(Object.keys(info.modules).sort(), Object.keys(details).sort());
    for (const name of Object.keys(info.modules)) {
      await module(browser, name, 1280, 'dark');
      await module(browser, name, 375, 'light');
    }
  } finally {
    await browser?.close();
    server.kill();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
