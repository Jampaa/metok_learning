// Clean-up for the legacy React app's service worker (vite-plugin-pwa,
// "sw.js"), which kept serving the old site from its cache after Yonten
// replaced it on Firebase Hosting (DECISIONS.md D72). Browsers re-check
// this file, find this version, and run it: it deletes the old app's
// caches, unregisters itself and reloads open tabs into Yonten. Flutter's
// own service worker and caches are left alone.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter((k) => !k.startsWith('flutter')).map((k) => caches.delete(k)));
    await self.registration.unregister();
    const tabs = await self.clients.matchAll({ type: 'window' });
    tabs.forEach((tab) => tab.navigate(tab.url));
  })());
});
