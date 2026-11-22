// Renders #full, #fg and #splash from icon.html to 1024x1024 PNGs via CDP.
// Usage: start Chrome with --remote-debugging-port=9333, then
//   node tool/branding/render.mjs file:///E:/path/to/tool/branding/icon.html assets/branding
// and rename full.png -> icon.png, fg.png -> icon_foreground.png (splash.png stays).
import { writeFileSync } from 'node:fs';

const [url, outDir] = process.argv.slice(2);
const targets = await (await fetch('http://127.0.0.1:9333/json')).json();
const ws = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl);
await new Promise((r) => (ws.onopen = r));
let id = 0;
const pending = new Map();
ws.onmessage = (m) => { const msg = JSON.parse(m.data); pending.get(msg.id)?.(msg); pending.delete(msg.id); };
const send = (method, params = {}) => new Promise((res) => { const i = ++id; pending.set(i, res); ws.send(JSON.stringify({ id: i, method, params })); });
const evaluate = async (expression) => (await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true })).result.result.value;

await send('Page.enable');
await send('Emulation.setDeviceMetricsOverride', { width: 1100, height: 3200, deviceScaleFactor: 1, mobile: false });
await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
await send('Page.navigate', { url });
await new Promise((r) => setTimeout(r, 1500));
console.log('font loaded:', await evaluate(`document.fonts.ready.then(() => document.fonts.check('900 100px "Noto Sans JP"'))`));

for (const name of ['full', 'fg', 'splash']) {
  const rect = await evaluate(`(() => { const r = document.getElementById('${name}').getBoundingClientRect(); return {x: r.x, y: r.y + scrollY, w: r.width, h: r.height}; })()`);
  const shot = await send('Page.captureScreenshot', {
    format: 'png',
    captureBeyondViewport: true,
    clip: { x: rect.x, y: rect.y, width: rect.w, height: rect.h, scale: 1 },
  });
  writeFileSync(`${outDir}/${name}.png`, Buffer.from(shot.result.data, 'base64'));
  console.log('saved', name, rect.w + 'x' + rect.h);
}
ws.close();
