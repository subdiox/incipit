// Offline navigation must work before the app and its language chunks load.
const offline = {
  en: ['Check your connection.', 'Retry'],
  ja: ['接続を確認してください。', '再試行'],
  'zh-Hant': ['請檢查網路連線。', '再試一次'],
  'zh-Hans': ['请检查网络连接。', '重试'],
  ko: ['네트워크 연결을 확인하세요.', '다시 시도'],
  fr: ['Vérifiez votre connexion.', 'Réessayer'],
  es: ['Comprueba tu conexión.', 'Reintentar'],
  de: ['Überprüfe deine Verbindung.', 'Erneut versuchen'],
  'pt-BR': ['Verifique sua conexão.', 'Tentar novamente'],
  it: ['Verifica la connessione.', 'Riprova'],
  id: ['Periksa koneksi internet Anda.', 'Coba lagi'],
  th: ['ตรวจสอบการเชื่อมต่ออินเทอร์เน็ต', 'ลองอีกครั้ง'],
  ru: ['Проверьте подключение к сети.', 'Повторить'],
}

function offlinePage() {
  const preferred = navigator.languages.map((tag) => {
    const locale = new Intl.Locale(tag)
    if (locale.language === 'zh') return 'zh-' + locale.maximize().script
    return locale.language === 'pt' ? 'pt-BR' : locale.language
  })
  const lang = preferred.find((tag) => Object.hasOwn(offline, tag)) || 'en'
  const [message, retry] = offline[lang]
  const html = '<!doctype html><html lang="' + lang + '"><meta name="viewport" content="width=device-width">' +
    '<title>Incipit</title><body style="background:#101827;color:white;text-align:center;padding:20vh 1rem;font:18px system-ui">' +
    '<h1>Incipit</h1><p>' + message + '</p><a style="color:#93c5fd" href="">' + retry + '</a>'
  return new Response(html, { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8' } })
}

// Keep authenticated pages and library files out of service worker storage.
self.addEventListener('fetch', (event) => {
  if (event.request.mode !== 'navigate') return
  event.respondWith(fetch(event.request).catch(offlinePage))
})
