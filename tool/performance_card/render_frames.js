// Renders card.html to PNG frames by calling its window.render(t) once per
// frame. Usage: node render_frames.js <card.html> <out-dir> <fps> <seconds>
const path = require('path');
const { chromium } = require('playwright-core');

(async () => {
  const [html, outDir, fps, secs] = process.argv.slice(2);
  const browser = await chromium.launch({ channel: 'chrome', headless: true });
  const context = await browser.newContext({
    viewport: { width: 1200, height: 520 },
    deviceScaleFactor: 1,
  });
  const page = await context.newPage();
  await page.goto('file://' + path.resolve(html));
  const card = await page.$('#card');
  const count = Math.round(Number(fps) * Number(secs));
  for (let i = 0; i < count; i++) {
    await page.evaluate((t) => window.render(t), i / Number(fps));
    const name = `f_${String(i).padStart(4, '0')}.png`;
    await card.screenshot({ path: path.join(outDir, name) });
  }
  await browser.close();
  console.log(`${count} frames`);
})();
