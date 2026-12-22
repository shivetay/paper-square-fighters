// Renderuje grafiki sklepu i ikony aplikacji z grafiki.html przez zainstalowanego Chrome'a.
// Użycie: node docs/sklep/render.mjs   (inna ścieżka do Chrome'a: zmienna CHROME)
import { spawn } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const chrome = spawn(process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe',
  ['--headless=new', '--remote-debugging-port=0', '--allow-file-access-from-files',
    `--user-data-dir=${mkdtempSync(join(tmpdir(), 'psf-render-'))}`, 'about:blank']);
const browser = await new Promise((ok) => chrome.stderr.on('data', (d) => {
  const m = /ws:\/\/\S+/.exec(String(d));
  if (m) ok(m[0]);
}));
const [page] = (await (await fetch(`http://${new URL(browser).host}/json`)).json()).filter((t) => t.type === 'page');
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((ok) => { ws.onopen = ok; });
let id = 0;
const pending = new Map();
ws.onmessage = (e) => { const m = JSON.parse(e.data); pending.get(m.id)?.(m.result); };
const send = (method, params = {}) => new Promise((ok) => {
  pending.set(++id, ok);
  ws.send(JSON.stringify({ id, method, params }));
});

async function render(kind, width, height, ...files) {
  await send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
  await send('Emulation.setDefaultBackgroundColorOverride', { color: { r: 0, g: 0, b: 0, a: 0 } });
  await send('Page.navigate', { url: `${pathToFileURL(join(here, 'grafiki.html'))}?k=${kind}` });
  for (;;) {
    const r = await send('Runtime.evaluate', { expression: `document.title==='ok'&&location.search==='?k=${kind}'` });
    if (r.result?.value === true) break;
    await new Promise((ok) => setTimeout(ok, 50));
  }
  const png = Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).data, 'base64');
  for (const f of files) {
    mkdirSync(dirname(resolve(here, f)), { recursive: true });
    writeFileSync(resolve(here, f), png);
  }
}

await render('icon', 512, 512, 'ikona-512.png');
await render('icon', 120, 120, 'logo-120.png');
await render('feature', 1024, 500, 'grafika-1024x500.png');
for (let n = 1; n <= 6; n++) await render(n, 1080, 1920, `telefon-${n}.png`);
const res = '../../client/android/app/src/main/res';
for (const [name, k] of [['mdpi', 1], ['hdpi', 1.5], ['xhdpi', 2], ['xxhdpi', 3], ['xxxhdpi', 4]]) {
  await render('icon', 48 * k, 48 * k, `${res}/mipmap-${name}/ic_launcher.png`);
  await render('fg', 108 * k, 108 * k, `${res}/mipmap-${name}/ic_launcher_foreground.png`);
  await render('bg', 108 * k, 108 * k, `${res}/mipmap-${name}/ic_launcher_background.png`);
}
send('Browser.close');
await new Promise((ok) => chrome.on('exit', ok));
