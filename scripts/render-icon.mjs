// Renders branding/icon.svg into the app icon set.
//   NODE_PATH=$(npm root -g) node scripts/render-icon.mjs   (needs Playwright)
// macOS icons get the rounded-rectangle shape with a transparent margin;
// the iPad icon is full-bleed and opaque (iOS applies its own mask).
import { createRequire } from 'node:module';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

// require() rather than import, so a globally installed Playwright is found.
const { chromium } = createRequire(import.meta.url)('playwright');

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = join(root, 'App/Glimpse/Assets.xcassets/AppIcon.appiconset');
const svg = readFileSync(join(root, 'branding/icon.svg'), 'utf8');

const browser = await chromium.launch();
async function render(file, pixels, mac) {
  const page = await browser.newPage({ viewport: { width: pixels, height: pixels } });
  // Apple's macOS grid: an 824pt rounded square inside a 1024pt canvas.
  const style = mac
    ? 'width:80.47%;height:80.47%;margin:9.765%;border-radius:18.2%;overflow:hidden'
    : 'width:100%;height:100%';
  await page.setContent(
    `<body style="margin:0;background:transparent"><div style="${style}">${svg}</div></body>`);
  await page.screenshot({ path: join(out, file), omitBackground: mac });
  await page.close();
}

const images = [];
for (const size of [16, 32, 128, 256, 512]) {
  for (const scale of [1, 2]) {
    const filename = `mac_${size}x${size}${scale === 2 ? '@2x' : ''}.png`;
    await render(filename, size * scale, true);
    images.push({ filename, idiom: 'mac', scale: `${scale}x`, size: `${size}x${size}` });
  }
}
await render('ios_1024.png', 1024, false);
images.push({ filename: 'ios_1024.png', idiom: 'universal', platform: 'ios', size: '1024x1024' });
await browser.close();

writeFileSync(join(out, 'Contents.json'),
  JSON.stringify({ images, info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
