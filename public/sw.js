// O app antigo guardava uma cópia das páginas no aparelho. Esta versão apaga a cópia e se desliga,
// para minhafirma.app abrir sempre o app novo. O navegador busca este arquivo sozinho.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(
  caches.keys().then(nomes => Promise.all(nomes.map(n => caches.delete(n)))).then(() => self.registration.unregister())
));
