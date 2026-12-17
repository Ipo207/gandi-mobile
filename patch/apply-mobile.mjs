#!/usr/bin/env node
/*
 * gandi-mobile 构建补丁：把「局域网 CLI 桥」模式与 PWA 元数据打进上游的 Gandi 3 编辑器。
 *
 * 用法：node patch/apply-mobile.mjs <上游 packages/editor 目录>
 *
 * 改动只有三处，且对官方行为是零影响（只有页面里注入了 window.__GANDI_MOBILE_BRIDGE__
 * 时才走桥模式，官方站点 / 桌面版保持原样）：
 *   1. src/agent/deviceConnection.ts：DEVICE_HUB_URL 可在运行时指向同源路径（桥），
 *      WebSocket 端点允许 <wsBase>/<port>，并跳过非 loopback 来源的拦截。
 *   2. index.html：补上 PWA 清单、iOS「添加到主屏幕」相关的 meta 与图标、service worker 注册。
 *   3. 把 app/pwa/ 下的清单、图标、sw.js 复制进 public/，随 vite 构建一起发布。
 *
 * 每个替换都要求精确命中一次，上游改了代码就立刻报错，而不是悄悄产出一个坏包。
 */
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(here, '..');
const editorDir = path.resolve(process.argv[2] ?? '');
if (!process.argv[2] || !fs.existsSync(path.join(editorDir, 'index.html'))) {
    console.error('用法：node patch/apply-mobile.mjs <gandi3/packages/editor 目录>');
    process.exit(1);
}

const read = file => fs.readFileSync(file, 'utf8');
const write = (file, text) => fs.writeFileSync(file, text);
const replaceOnce = (file, label, search, replacement) => {
    const text = read(file);
    const first = text.indexOf(search);
    if (first === -1) throw new Error(`[${label}] 找不到要替换的代码：${file}`);
    if (text.indexOf(search, first + search.length) !== -1) throw new Error(`[${label}] 匹配到多处：${file}`);
    write(file, text.slice(0, first) + replacement + text.slice(first + search.length));
    console.log(`  ✓ ${label}`);
};

const deviceFile = path.join(editorDir, 'src/agent/deviceConnection.ts');
const indexPath = path.join(editorDir, 'index.html');

/* ── 1. deviceConnection.ts ─────────────────────────────────────────────── */

replaceOnce(
    deviceFile,
    'mobile bridge hook (DEVICE_HUB_URL)',
    "export const DEVICE_HUB_URL = 'http://127.0.0.1:17396';",
    `/**
 * gandi-mobile：由局域网 CLI 桥注入 window.__GANDI_MOBILE_BRIDGE__ 时启用桥模式。
 * hub 是同源相对路径（""），wsBase 形如 ws://<host>/__ws，编辑器 WS 走 <wsBase>/<port>。
 * 未注入（官方站点、桌面版）时与上游完全一致。
 */
const MOBILE_BRIDGE: {hub: string; wsBase: string} | null = (() => {
    try {
        const raw = (globalThis as {__GANDI_MOBILE_BRIDGE__?: unknown}).__GANDI_MOBILE_BRIDGE__;
        if (!raw || typeof raw !== 'object') return null;
        const value = raw as {hub?: unknown; wsBase?: unknown};
        return typeof value.hub === 'string' && typeof value.wsBase === 'string'
            ? {hub: value.hub, wsBase: value.wsBase} : null;
    } catch { return null; }
})();
export const DEVICE_HUB_URL = MOBILE_BRIDGE ? MOBILE_BRIDGE.hub : 'http://127.0.0.1:17396';`
);

replaceOnce(
    deviceFile,
    'allow bridge wsEndpoint',
    `    // Validate the raw spelling, not a normalized URL (which can hide paths/credentials).
    const endpoint = /^ws:\\/\\/127\\.0\\.0\\.1:([1-9][0-9]{0,4})\\/?$/.exec(value.wsEndpoint);
    if (!endpoint || Number(endpoint[1]) > 65535) throw malformed();
    const normalized = new URL(value.wsEndpoint);
    if (normalized.pathname !== '/' || normalized.search || normalized.hash ||
        normalized.username || normalized.password) throw malformed();`,
    `    // Validate the raw spelling, not a normalized URL (which can hide paths/credentials).
    const endpoint = /^ws:\\/\\/127\\.0\\.0\\.1:([1-9][0-9]{0,4})\\/?$/.exec(value.wsEndpoint);
    // gandi-mobile 桥模式：只额外接受 <wsBase>/<port> 这一种形状，端口仍然逐个校验。
    const bridgeEndpoint = !endpoint && MOBILE_BRIDGE && value.wsEndpoint.startsWith(MOBILE_BRIDGE.wsBase + '/')
        ? /^ws:\\/\\/([^/?#]+)\\/__ws\\/([1-9][0-9]{0,4})\\/?$/.exec(value.wsEndpoint) : null;
    if (bridgeEndpoint && value.wsEndpoint !== MOBILE_BRIDGE!.wsBase + '/' + bridgeEndpoint[2]) throw malformed();
    const port = endpoint ? endpoint[1] : bridgeEndpoint ? bridgeEndpoint[2] : '';
    if (!port || Number(port) > 65535) throw malformed();
    const normalized = new URL(value.wsEndpoint);
    if ((!endpoint && normalized.pathname === '/') || normalized.search || normalized.hash ||
        normalized.username || normalized.password) throw malformed();`
);

replaceOnce(
    deviceFile,
    'bridge skips website authorization',
    `    const usesWebsiteAuthorization = (): boolean => options.websiteAuthorization === true ||
        !/^http:\\/\\/127\\.0\\.0\\.1(?::[1-9][0-9]{0,4})?$/.test(origin());`,
    `    const usesWebsiteAuthorization = (): boolean => MOBILE_BRIDGE ? false : (options.websiteAuthorization === true ||
        !/^http:\\/\\/127\\.0\\.0\\.1(?::[1-9][0-9]{0,4})?$/.test(origin()));`
);

replaceOnce(
    deviceFile,
    'bridge bypasses origin allowlist',
    `    const checkOrigin = (): void => {
        const value = origin();
        if (TRUSTED_SITES.includes(value)) return;`,
    `    const checkOrigin = (): void => {
        const value = origin();
        // 桥本身就是同源反代，页面的来源由桥自己注入的标记确认（只认 setup 注入的脚本）。
        if (MOBILE_BRIDGE) return;
        if (TRUSTED_SITES.includes(value)) return;`
);

/* ── 2. index.html：PWA / iOS 主屏幕 ────────────────────────────────────── */

const pwaHead = `
    <!-- gandi-mobile: PWA / iOS「添加到主屏幕」 -->
    <link rel="manifest" href="./manifest.webmanifest" />
    <meta name="theme-color" content="#16191f" />
    <meta name="mobile-web-app-capable" content="yes" />
    <meta name="apple-mobile-web-app-capable" content="yes" />
    <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
    <meta name="apple-mobile-web-app-title" content="Gandi 3" />
    <link rel="apple-touch-icon" href="./icons/apple-touch-icon.png" />
    <script>
      if ('serviceWorker' in navigator && location.protocol === 'https:') {
        window.addEventListener('load', function () { navigator.serviceWorker.register('./sw.js').catch(function () {}); });
      }
    </script>
    <!-- gandi-mobile：把编辑器的「发布」接到原生发布页（App 内走 WKWebView message handler） -->
    <script>
      (function () {
        function toBase64(buf) {
          var bytes = new Uint8Array(buf), chunks = [], step = 0x8000;
          for (var i = 0; i < bytes.length; i += step) {
            chunks.push(String.fromCharCode.apply(null, bytes.subarray(i, i + step)));
          }
          return btoa(chunks.join(''));
        }
        window.GandiEditorHost = {
          openPublishDialog: function (data) {
            try {
              var handlers = window.webkit && window.webkit.messageHandlers;
              if (handlers && handlers.gandiPublish) {
                handlers.gandiPublish.postMessage({
                  title: (data && data.title) || '',
                  sb3: toBase64(data.sb3),
                  cover: (data && data.cover) || null
                });
                return Promise.resolve({opened: true});
              }
              var blob = new Blob([data.sb3], {type: 'application/zip'});
              var a = document.createElement('a');
              a.href = URL.createObjectURL(blob);
              a.download = ((data && data.title) || 'project') + '.sb3';
              document.body.appendChild(a);
              a.click();
              setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 2000);
              return Promise.resolve({opened: true});
            } catch (e) {
              return Promise.resolve({opened: false});
            }
          }
        };
      })();
    </script>
`;
replaceOnce(indexPath, 'PWA head tags', '  </head>', pwaHead + '  </head>');
replaceOnce(indexPath, 'page title', '<title>Gandi 3.0</title>', '<title>Gandi 3 · 手机版</title>');

/* ── 3. 复制 PWA 静态文件到 public/ ────────────────────────────────────── */

const pwaSrc = path.join(repoRoot, 'app/pwa');
const publicDir = path.join(editorDir, 'public');
fs.mkdirSync(path.join(publicDir, 'icons'), {recursive: true});
for (const file of ['manifest.webmanifest', 'sw.js']) {
    fs.copyFileSync(path.join(pwaSrc, file), path.join(publicDir, file));
    console.log(`  ✓ public/${file}`);
}
for (const file of fs.readdirSync(path.join(pwaSrc, 'icons'))) {
    fs.copyFileSync(path.join(pwaSrc, 'icons', file), path.join(publicDir, 'icons', file));
    console.log(`  ✓ public/icons/${file}`);
}

console.log('gandi-mobile patch applied.');