#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && /usr/bin/time -p pwd)"
cd "$PROJECT_DIR"

: "${CAPTURE_URL:?Set CAPTURE_URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

/usr/bin/time -p node <<'JS'
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { readFileSync, mkdirSync } from 'node:fs';

const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const require = createRequire(join(runtime, 'package.json'));
const { chromium } = require('playwright');
const configPath = join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json');
const config = JSON.parse(readFileSync(configPath, 'utf8'));
if (process.platform === 'linux') {
  process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim();
}

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
mkdirSync(output, { recursive: true });
let browser;
let exitCode = 0;

const fail = (error, code) => {
  console.error(error?.stack || error);
  exitCode = code;
};

try {
  try {
    browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  } catch (error) {
    fail(error, 75);
  }

  if (browser) {
    for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
      let page;
      try {
        page = await browser.newPage({ viewport: { width, height } });
        page.setDefaultTimeout(30000);
        const renderingErrors = [];
        page.on('pageerror', error => renderingErrors.push(error.message));
        page.on('console', message => {
          if (message.type() === 'error') renderingErrors.push(message.text());
        });

        let response;
        try {
          response = await page.goto(url, { waitUntil: 'load', timeout: 45000 });
        } catch (error) {
          fail(error, 75);
          break;
        }

        if (!response || !response.ok()) {
          const status = response?.status() || 0;
          const code = [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1;
          fail(new Error(`HTTP ${status} loading preview: ${url}`), code);
          break;
        }

        await page.locator('body').waitFor({ state: 'visible', timeout: 30000 });
        await page.waitForFunction(() => document.fonts.status === 'loaded', null, { timeout: 30000 });
        await page.waitForTimeout(1200);

        await page.screenshot({ path: join(output, `final-${name}.png`), timeout: 30000, fullPage: true });

        if (renderingErrors.length) {
          fail(new Error(`Rendering defects detected: ${renderingErrors.join('; ')}`), 1);
        }
      } catch (error) {
        const transient = error.name === 'TimeoutError' || error.name === 'Net::ERR_ABORTED';
        fail(error, transient ? 75 : 1);
      } finally {
        await page?.close().catch(() => {});
      }
      if (exitCode) break;
    }
  }
} finally {
  await browser?.close().catch(error => {
    if (!exitCode) fail(error, 75);
  });
}

process.exit(exitCode);
JS
