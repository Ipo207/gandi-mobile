/* gandi-mobile service worker：让「添加到主屏幕」后的编辑器在弱网/断网时还能打开最近用过的版本。 */
const VERSION = 'gandi-mobile-v1';

self.addEventListener('install', event => {
    event.waitUntil(
        caches.open(VERSION)
            .then(cache => cache.addAll(['./', './index.html', './manifest.webmanifest']))
            .catch(() => {})
            .then(() => self.skipWaiting())
    );
});

self.addEventListener('activate', event => {
    event.waitUntil(
        caches.keys()
            .then(keys => Promise.all(keys.filter(key => key !== VERSION).map(key => caches.delete(key))))
            .then(() => self.clients.claim())
    );
});

self.addEventListener('fetch', event => {
    const request = event.request;
    if (request.method !== 'GET') return;
    const url = new URL(request.url);
    if (url.origin !== self.location.origin) return;
    // 只接管编辑器静态资源，不碰 CLI 桥的接口。
    if (url.pathname.includes('/__')) return;

    if (request.mode === 'navigate') {
        event.respondWith(
            fetch(request)
                .then(response => {
                    const copy = response.clone();
                    caches.open(VERSION).then(cache => cache.put('./index.html', copy)).catch(() => {});
                    return response;
                })
                .catch(() => caches.match('./index.html').then(hit => hit || caches.match('./')))
        );
        return;
    }

    const cacheable = /\/(assets|blocks|icons|reports)\//.test(url.pathname) ||
        /\.(js|css|wasm|png|svg|woff2?|ttf|sf2|sf3)(\?|$)/.test(url.pathname) ||
        url.pathname.endsWith('/runner.html');
    if (!cacheable) return;

    event.respondWith(
        caches.match(request).then(hit => hit || fetch(request).then(response => {
            if (response.ok && response.type === 'basic') {
                const copy = response.clone();
                caches.open(VERSION).then(cache => cache.put(request, copy)).catch(() => {});
            }
            return response;
        }))
    );
});