#!/usr/bin/env node
/*
 * gandi-mobile 局域网 CLI 桥
 *
 * 作用：让同一 Wi-Fi 下的 iPhone / 安卓手机浏览器打开完整 Gandi 3 编辑器，
 * 并把页面里的 gandi CLI 请求转发给电脑本机 127.0.0.1:17396 的 device hub，
 * 于是「手机上打开编辑器，电脑上跑 gandi 命令（gandi pull / push / run）」就能打通。
 *
 * 零依赖，Node.js >= 20。用法：
 *   node bridge/gandi-mobile-bridge.mjs                 # 默认端口 8787
 *   node bridge/gandi-mobile-bridge.mjs --site ./site   # 用本地构建产物（离线、不经 Pages）
 *
 * 原理：
 *   编辑器客户端请求的 hub 地址被桥注入为同源相对路径（hub: ""），桥把这些路径转发到
 *   127.0.0.1:17396，并改写 Host / Origin 以通过 device hub 的 loopback 校验；
 *   /editor/connect 返回的 ws://127.0.0.1:<port> 改写成 ws://<手机看到的地址>/__ws/<port>，
 *   桥再把这条 WebSocket 原样转给 127.0.0.1:<port>。
 *   另外提供 /__console 小终端，可在手机上直接敲 gandi 子命令（需要启动时打印的 token）。
 */
import http from 'node:http';
import https from 'node:https';
import net from 'node:net';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import {spawn} from 'node:child_process';
import {randomBytes} from 'node:crypto';

/* ── 参数 ─────────────────────────────────────────────────────────────── */
const args = process.argv.slice(2);
const arg = (name, fallback) => {
    const i = args.indexOf(`--${name}`);
    return i !== -1 && args[i + 1] ? args[i + 1] : fallback;
};
const PORT = Number(arg('port', process.env.GANDI_MOBILE_PORT ?? 8787));
const HOST = arg('host', process.env.GANDI_MOBILE_HOST ?? '0.0.0.0');
const HUB = new URL(arg('hub', process.env.GANDI_CLI_HUB ?? 'http://127.0.0.1:17396'));
const PAGES = new URL(arg('pages', process.env.GANDI_MOBILE_PAGES ?? 'https://ipo207.github.io/gandi-mobile/'));
const SITE = arg('site', process.env.GANDI_MOBILE_SITE ?? '');
const EDITOR_ORIGIN = `http://127.0.0.1:${PORT}`; // 桥在 hub 眼里冒充的 loopback 编辑器来源
const TOKEN = randomBytes(12).toString('hex');
const MAX_BODY = 1024 * 1024;

const log = (...parts) => console.log(...parts);

/* ── 把编辑器请求转发给本机 device hub ───────────────────────────────── */
const isHubRoute = pathname => pathname === '/authorize' || pathname === '/device/revoke' ||
    pathname.startsWith('/device/') || pathname.startsWith('/editor/') || pathname.startsWith('/website/');

const hubOriginFor = (pathname, method, contentType) => {
    // hub 的人机授权页（GET/POST 表单）要求 Origin 等于 hub 自己的 origin
    if (pathname === '/authorize') return HUB.origin;
    if (pathname === '/device/revoke' && !(contentType ?? '').toLowerCase().includes('application/json')) return HUB.origin;
    return EDITOR_ORIGIN;
};

const readBody = req => new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', chunk => {
        size += chunk.length;
        if (size > MAX_BODY) { reject(new Error('body too large')); req.destroy(); return; }
        chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
});

const fetchHub = async req => {
    const body = req.method === 'GET' || req.method === 'HEAD' ? null : await readBody(req);
    const pathname = new URL(req.url, 'http://x').pathname;
    const headers = {...req.headers};
    delete headers['accept-encoding']; // 需要读明文 JSON 才能改写 wsEndpoint
    delete headers.referer;
    delete headers['x-forwarded-for'];
    headers.host = HUB.host;
    headers.origin = hubOriginFor(pathname, req.method, req.headers['content-type']);
    if (body) headers['content-length'] = String(body.length);

    const upstream = await new Promise((resolve, reject) => {
        const request = http.request({hostname: HUB.hostname, port: Number(HUB.port), path: req.url, method: req.method, headers}, resolve);
        request.on('error', reject);
        request.setTimeout(20000, () => request.destroy(new Error('hub timeout')));
        if (body) request.write(body);
        request.end();
    });
    const chunks = [];
    for await (const chunk of upstream) chunks.push(chunk);
    let payload = Buffer.concat(chunks);

    // /editor/connect 的应答里把「编辑器要连的 WS 地址」改写成经桥的地址
    if (pathname === '/editor/connect' && upstream.statusCode === 200) {
        const publicHost = req.headers.host || `127.0.0.1:${PORT}`;
        payload = Buffer.from(payload.toString('utf8').replace(/"wsEndpoint":"ws:\/\/127\.0\.0\.1:(\d+)"/g,
            (_match, port) => `"wsEndpoint":"ws://${publicHost}/__ws/${port}"`), 'utf8');
    }
    return {upstream, payload};
};

const sendHubResponse = (res, {upstream, payload}) => {
    const output = {};
    for (const [name, value] of Object.entries(upstream.headers)) {
        const lower = name.toLowerCase();
        if (lower.startsWith('access-control-') || lower === 'content-length' || lower === 'transfer-encoding' || lower === 'content-encoding') continue;
        output[name] = value;
    }
    output['content-length'] = String(payload.length);
    res.writeHead(upstream.statusCode ?? 502, output);
    res.end(payload);
};

/* ── 编辑器页面：Pages 代理或本地目录，并注入桥脚本 ──────────────────── */
const INJECT = '<script>window.__GANDI_MOBILE_BRIDGE__={hub:"",wsBase:(location.protocol==="https:"?"wss://":"ws://")+location.host+"/__ws"};</script>';
const injectBridge = html => {
    const text = html.toString('utf8');
    return text.includes('</head>') ? text.replace('</head>', `${INJECT}\n</head>`) : INJECT + text;
};

const MIME = {
    '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
    '.css': 'text/css; charset=utf-8', '.json': 'application/json; charset=utf-8', '.webmanifest': 'application/manifest+json',
    '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.gif': 'image/gif', '.svg': 'image/svg+xml',
    '.ico': 'image/x-icon', '.wasm': 'application/wasm', '.woff': 'font/woff', '.woff2': 'font/woff2', '.ttf': 'font/ttf',
    '.mp3': 'audio/mpeg', '.wav': 'audio/wav', '.ogg': 'audio/ogg', '.sf2': 'application/octet-stream', '.sf3': 'application/octet-stream',
    '.glsl': 'text/plain; charset=utf-8', '.txt': 'text/plain; charset=utf-8'
};

const serveLocal = (req, res) => {
    const pathname = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    let file = path.normalize(path.join(SITE, pathname));
    if (file !== SITE && !file.startsWith(SITE + path.sep)) { res.writeHead(403); res.end('forbidden'); return; }
    if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
    if (!fs.existsSync(file)) { res.writeHead(404, {'Content-Type': 'text/plain; charset=utf-8'}); res.end('not found'); return; }
    const ext = path.extname(file).toLowerCase();
    let data = fs.readFileSync(file);
    if (ext === '.html') data = Buffer.from(injectBridge(data), 'utf8');
    res.writeHead(200, {'Content-Type': MIME[ext] ?? 'application/octet-stream', 'Cache-Control': 'no-cache'});
    res.end(data);
};

const proxyPages = (req, res) => {
    const upstreamBase = PAGES.pathname.endsWith('/') ? PAGES.pathname : PAGES.pathname + '/';
    const rel = req.url === '/' ? '' : req.url.replace(/^\//, '');
    const target = new URL(upstreamBase + rel, PAGES.origin);
    const client = target.protocol === 'https:' ? https : http;
    const request = client.request(target, {method: req.method, headers: {'user-agent': req.headers['user-agent'] ?? 'gandi-mobile-bridge', 'accept-encoding': 'identity'}}, upstream => {
        const type = String(upstream.headers['content-type'] ?? '');
        const headers = {...upstream.headers};
        delete headers['content-encoding'];
        delete headers['transfer-encoding'];
        delete headers['content-length'];
        delete headers['content-security-policy'];
        delete headers['x-frame-options'];
        if (type.includes('text/html')) {
            const chunks = [];
            upstream.on('data', chunk => chunks.push(chunk));
            upstream.on('end', () => {
                const data = Buffer.from(injectBridge(Buffer.concat(chunks)), 'utf8');
                headers['content-length'] = String(data.length);
                res.writeHead(upstream.statusCode ?? 200, headers);
                res.end(data);
            });
            return;
        }
        res.writeHead(upstream.statusCode ?? 200, headers);
        upstream.pipe(res);
    });
    request.on('error', error => {
        if (!res.headersSent) res.writeHead(502, {'Content-Type': 'text/plain; charset=utf-8'});
        res.end(`无法访问 ${target.href}：${error.message}\n可以用 --site <本地构建目录> 离线运行。`);
    });
    request.setTimeout(30000, () => request.destroy(new Error('pages timeout')));
    request.end();
};

/* ── /__cli/exec：手机上远程跑 gandi 命令 ────────────────────────────── */
const runGandi = (cmdArgs, timeoutMs = 120000) => new Promise(resolve => {
    let child;
    try {
        child = spawn('gandi', cmdArgs, {shell: process.platform === 'win32', windowsHide: true, env: process.env});
    } catch (error) {
        resolve({ok: false, code: -1, stdout: '', stderr: String(error.message ?? error)});
        return;
    }
    let stdout = '';
    let stderr = '';
    let done = false;
    const finish = (code, extra = '') => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        resolve({ok: code === 0, code, stdout, stderr: stderr + extra});
    };
    const timer = setTimeout(() => { try { child.kill(); } catch { /* ignore */ } finish(-2, `\n[超时 ${timeoutMs / 1000}s，命令被终止]`); }, timeoutMs);
    child.stdout?.on('data', chunk => { stdout += chunk.toString('utf8'); });
    child.stderr?.on('data', chunk => { stderr += chunk.toString('utf8'); });
    child.on('error', error => finish(-1, `\n${error.code === 'ENOENT' ? '找不到 gandi 命令：先运行 npm install -g @kukemc/gandi-cli' : error.message}`));
    child.on('close', code => finish(code ?? 0));
});

const handleExec = async (req, res) => {
    if (req.method !== 'POST' || req.headers['x-bridge-token'] !== TOKEN) {
        res.writeHead(403, {'Content-Type': 'application/json; charset=utf-8'});
        res.end(JSON.stringify({ok: false, error: 'invalid token'}));
        return;
    }
    let payload;
    try { payload = JSON.parse((await readBody(req)).toString('utf8')); } catch { payload = null; }
    const cmdArgs = payload && Array.isArray(payload.args) ? payload.args.map(String) : [];
    if (!cmdArgs.length || cmdArgs.length > 64 || cmdArgs.some(value => value.length > 2000) || cmdArgs[0] === 'revoke' && cmdArgs.includes('--force')) {
        res.writeHead(400, {'Content-Type': 'application/json; charset=utf-8'});
        res.end(JSON.stringify({ok: false, error: 'bad args'}));
        return;
    }
    const result = await runGandi(cmdArgs);
    res.writeHead(200, {'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store'});
    res.end(JSON.stringify(result));
};

const CONSOLE_HTML = `<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>Gandi CLI · 手机终端</title>
<style>
  :root { color-scheme: dark; } html,body { margin:0; background:#0f1115; color:#e6e9ef; font:15px/1.5 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace; }
  header { display:flex; gap:8px; align-items:center; padding:12px 14px; border-bottom:1px solid #242936; }
  header b { color:#ffe600; font-size:16px; } header a { color:#12e8e0; text-decoration:none; margin-left:auto; }
  #out { white-space:pre-wrap; word-break:break-word; padding:12px 14px; min-height:40vh; font-size:13px; }
  .row { display:flex; gap:8px; padding:8px 14px 0; } input { flex:1; min-width:0; padding:12px; border-radius:10px; border:1px solid #2a3140; background:#161a22; color:inherit; font:inherit; }
  button { padding:10px 14px; border-radius:10px; border:0; background:#ffe600; color:#111; font-weight:700; }
  .chips { display:flex; flex-wrap:wrap; gap:8px; padding:10px 14px; } .chip { background:#1d2330; color:#cfd6e4; font-weight:500; padding:8px 10px; border-radius:999px; font-size:13px; }
  footer { padding:10px 14px 28px; color:#7d8698; font-size:12px; }
</style>
<header><b>gandi</b><span>手机终端</span><a href="/">编辑器 →</a></header>
<div id="out">点下面的快捷命令，或在输入框敲 gandi 子命令（不用带 gandi 前缀）。</div>
<div class="row"><input id="cmd" placeholder="up  /  editors  /  run --frames 60" autocomplete="off" autocapitalize="off" spellcheck="false"><button onclick="run()">运行</button></div>
<div class="chips" id="chips"></div>
<footer>命令在电脑上执行，结果原样回传。首次连接：先在编辑器里「设置 → CLI → 连接 CLI」授权。</footer>
<script>
const token = new URLSearchParams(location.search).get('token') || '';
const out = document.getElementById('out');
const cmd = document.getElementById('cmd');
const presets = ['up', 'editors', 'state', 'run --frames 60', 'files', 'guide game', 'pull game', 'push game', 'revoke'];
for (const p of presets) { const b = document.createElement('button'); b.className = 'chip'; b.textContent = p; b.onclick = () => { cmd.value = p; run(); }; document.getElementById('chips').appendChild(b); }
function split(s) { const r = []; let cur = '', q = ''; for (const ch of s.trim()) { if (q) { if (ch === q) q = ''; else cur += ch; } else if (ch === '"' || ch === "'") q = ch; else if (/\\s/.test(ch)) { if (cur) { r.push(cur); cur = ''; } } else cur += ch; } if (cur) r.push(cur); return r; }
async function run() {
  const args = split(cmd.value); if (!args.length) return;
  out.textContent += '\\n$ gandi ' + args.join(' ') + '\\n';
  try {
    const res = await fetch('/__cli/exec', {method: 'POST', headers: {'Content-Type': 'application/json', 'X-Bridge-Token': token}, body: JSON.stringify({args})});
    const data = await res.json();
    out.textContent += (data.stdout || '') + (data.stderr ? '\\n[stderr] ' + data.stderr : '') + '\\n[exit ' + data.code + ']\\n';
  } catch (e) { out.textContent += '请求失败：' + e.message + '\\n'; }
  out.scrollIntoView(false);
}
cmd.addEventListener('keydown', e => { if (e.key === 'Enter') run(); });
</script></html>`;

/* ── WebSocket 转发：/__ws/<port> → 127.0.0.1:<port> ─────────────────── */
const handleUpgrade = (req, socket, head) => {
    const match = /^\/__ws\/(\d{1,5})\/?$/.exec((req.url ?? '').split('?')[0]);
    if (!match) { socket.destroy(); return; }
    const port = Number(match[1]);
    if (!(port > 0 && port <= 65535)) { socket.destroy(); return; }
    const upstream = net.connect(port, '127.0.0.1', () => {
        const lines = [`GET ${req.url} HTTP/1.1`, `Host: 127.0.0.1:${port}`, `Origin: ${EDITOR_ORIGIN}`];
        for (let i = 0; i < req.rawHeaders.length; i += 2) {
            const name = req.rawHeaders[i];
            const lower = name.toLowerCase();
            if (lower === 'host' || lower === 'origin') continue;
            lines.push(`${name}: ${req.rawHeaders[i + 1]}`);
        }
        upstream.write(lines.join('\r\n') + '\r\n\r\n');
        if (head?.length) upstream.write(head);
        upstream.pipe(socket);
        socket.pipe(upstream);
    });
    upstream.on('error', () => socket.destroy());
    socket.on('error', () => upstream.destroy());
};

/* ── HTTP 入口 ────────────────────────────────────────────────────────── */
const server = http.createServer(async (req, res) => {
    try {
        const {pathname} = new URL(req.url, 'http://x');
        if (pathname === '/__console') { res.writeHead(200, {'Content-Type': 'text/html; charset=utf-8'}); res.end(CONSOLE_HTML); return; }
        if (pathname === '/__cli/exec') { await handleExec(req, res); return; }
        if (pathname === '/__bridge/health') { res.writeHead(200, {'Content-Type': 'application/json; charset=utf-8'}); res.end(JSON.stringify({ok: true, hub: HUB.origin, site: SITE || PAGES.href})); return; }
        if (isHubRoute(pathname)) { sendHubResponse(res, await fetchHub(req)); return; }
        if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405); res.end('method not allowed'); return; }
        if (SITE) serveLocal(req, res); else proxyPages(req, res);
    } catch (error) {
        if (!res.headersSent) res.writeHead(502, {'Content-Type': 'text/plain; charset=utf-8'});
        res.end(`bridge error: ${error?.message ?? error}`);
    }
});
server.on('upgrade', handleUpgrade);

const ips = () => {
    const list = [];
    for (const entries of Object.values(os.networkInterfaces())) {
        for (const entry of entries ?? []) if (entry.family === 'IPv4' && !entry.internal) list.push(entry.address);
    }
    return list;
};

const checkHub = () => new Promise(resolve => {
    const request = http.get({hostname: HUB.hostname, port: Number(HUB.port), path: '/service/status', headers: {authorization: 'x'}}, response => {
        response.resume();
        resolve(response.statusCode !== undefined);
    });
    request.on('error', () => resolve(false));
    request.setTimeout(1500, () => { request.destroy(); resolve(false); });
});

server.listen(PORT, HOST, async () => {
    const up = await checkHub();
    log('\n  Gandi 3 手机版 · 局域网 CLI 桥已启动');
    log('  ──────────────────────────────────────────');
    for (const ip of ips()) log(`  手机打开编辑器：  http://${ip}:${PORT}/`);
    for (const ip of ips()) log(`  手机 CLI 终端：   http://${ip}:${PORT}/__console?token=${TOKEN}`);
    log(`  本机编辑器：      http://127.0.0.1:${PORT}/`);
    log(`  内容来源：        ${SITE ? `本地目录 ${SITE}` : PAGES.href}`);
    log(`  CLI hub：         ${HUB.origin}  ${up ? '（在运行）' : '（未检测到，请先在电脑上运行：gandi start 或 gandi up）'}`);
    log('  提示：手机需和电脑在同一 Wi-Fi；首次连接在编辑器「设置 → CLI → 连接 CLI」里点授权。\n');
});