// Keep authenticated pages and library files out of service worker storage.
self.addEventListener('fetch', event => {
  if (event.request.mode !== 'navigate') return
  event.respondWith(fetch(event.request).catch(() => new Response(
    '<!doctype html><meta name="viewport" content="width=device-width"><title>Incipit</title><body style="background:#101827;color:white;text-align:center;padding:20vh 1rem;font:18px system-ui"><h1>Incipit</h1><p>接続を確認してください / Check your connection</p><a style="color:#93c5fd" href="">再試行 / Retry</a>',
    { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8' } }
  )))
})
