#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAPTURE_URL="${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
CAPTURE_DIR="${CAPTURE_DIR:?Set CAPTURE_DIR to an evidence directory outside the project}"
export PROJECT_DIR CAPTURE_URL CAPTURE_DIR

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p node --input-type=module <<'NODE'
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const runtime = path.join(process.env.HOME, '.local/share/omgithub-playwright');
const requireFromRuntime = createRequire(path.join(runtime, 'package.json'));
const { chromium } = requireFromRuntime('playwright');
const config = JSON.parse(fs.readFileSync(path.join(runtime, 'linux.json'), 'utf8'));
const target = new URL(process.env.CAPTURE_URL);
const output = process.env.CAPTURE_DIR;
if (!['http:', 'https:'].includes(target.protocol)) throw new Error('CAPTURE_URL must use HTTP or HTTPS.');
if (path.resolve(output).startsWith(path.resolve(process.env.PROJECT_DIR) + path.sep)) throw new Error('CAPTURE_DIR must be outside the project source.');

const timed = async (label, action) => {
  const start = process.hrtime.bigint();
  try { return await action(); }
  finally { console.log(`timing ${label}: ${(Number(process.hrtime.bigint() - start) / 1e9).toFixed(3)}s`); }
};
const transient = error => Object.assign(error instanceof Error ? error : new Error(String(error)), { exitCode: 75 });
let browser;
let exitCode = 0;
try {
  const launch = { ...config.browser.launchOptions };
  delete launch.channel;
  delete launch.headless;
  launch.headless = true;
  launch.executablePath = process.env.CHROMIUM_PATH || '/usr/bin/chromium';
  browser = await timed('browser launch', () => chromium.launch(launch).catch(transient));
  for (const [view, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await timed(`${view} page creation`, () => browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 }).catch(transient));
    const pageErrors = [];
    page.on('pageerror', error => pageErrors.push(error.message));
    let response;
    try {
      response = await timed(`${view} navigation`, () => page.goto(process.env.CAPTURE_URL, { waitUntil: 'load', timeout: 45000 }).catch(transient));
    } catch (error) {
      await page.close().catch(() => {});
      throw error;
    }
    if (!response || !response.ok()) {
      await page.close().catch(() => {});
      const status = response?.status();
      throw Object.assign(new Error(`Preview navigation returned HTTP ${status || 'no response'}`), {
        exitCode: !status || [408, 425, 429, 500, 502, 503, 504].includes(status) ? 75 : 1
      });
    }
    await timed(`${view} render readiness`, async () => {
      await page.locator('#train').waitFor({ state: 'visible', timeout: 20000 });
      await page.locator('#archer').waitFor({ state: 'visible', timeout: 20000 });
      await page.waitForFunction(() => window.THREE && document.querySelector('canvas')?.width > 0 && document.querySelector('canvas')?.height > 0, { timeout: 20000 });
      await page.waitForTimeout(1200);
      const rendered = await page.evaluate(() => {
        const canvas = document.querySelector('canvas');
        const buttons = [...document.querySelectorAll('button')].map(button => button.textContent || '').join(' ');
        return {
          canvas: !!canvas && canvas.width >= 300 && canvas.height >= 200,
          controls: buttons.includes('Train Footman') && buttons.includes('Train Ranger'),
          hud: !!document.querySelector('.top') && !!document.querySelector('.bar'),
          title: document.title
        };
      });
      if (!rendered.canvas || !rendered.controls || !rendered.hud || !rendered.title) throw new Error(`Rendered game check failed: ${JSON.stringify(rendered)}`);
      if (pageErrors.length) throw new Error(`Browser runtime errors: ${pageErrors.join('; ')}`);
    });
    await timed(`${view} screenshot`, () => page.screenshot({ path: path.join(output, `final-${view}.png`), fullPage: false, timeout: 30000 }).catch(transient));
    await timed(`${view} browser page close`, () => page.close().catch(transient));
  }
} catch (error) {
  console.error(error);
  exitCode = error.exitCode || (error.name === 'TimeoutError' ? 75 : 1);
} finally {
  if (browser) await timed('browser close', () => browser.close().catch(error => { console.error(error); exitCode ||= 75; }));
}
process.exitCode = exitCode;
NODE
