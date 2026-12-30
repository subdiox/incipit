import { useEffect, useState } from 'react'
import { useI18n } from '@/i18n'
import { mediaUrl } from '@/lib/api'
import type { Book } from '@/types'
import { IconBook } from './icons'

export function AppleBooks({ book }: { book: Book }) {
  const { t } = useI18n()
  const [file, setFile] = useState<File>()
  const [busy, setBusy] = useState(false)
  const [fallback, setFallback] = useState(false)
  const [controller, setController] = useState<AbortController>()
  useEffect(() => () => controller?.abort(), [controller])
  const url = mediaUrl.file(book.id) + '?target=books'

  async function prepare() {
    setBusy(true)
    try {
      const request = new AbortController()
      setController(request)
      const response = await fetch(url, { signal: request.signal })
      const type = response.headers.get('Content-Type')?.split(';')[0]
      if (!response.ok || (type !== 'application/epub+zip' && type !== 'application/pdf')) {
        throw new Error('Book export failed')
      }
      const ext = type === 'application/pdf' ? 'pdf' : 'epub'
      const name = book.title.replace(/[/\\:*?"<>|]/g, '_') + '.' + ext
      const copy = new File([await response.blob()], name, { type })
      setFile(copy)
      if (!navigator.canShare({ files: [copy] })) setFallback(true)
    } catch {
      setFallback(true)
    } finally {
      setBusy(false)
    }
  }

  async function share(copy: File) {
    try {
      await navigator.share({ files: [copy] })
      setFile(undefined)
    } catch (error) {
      if (!(error instanceof DOMException && error.name === 'AbortError')) setFallback(true)
    }
  }

  const [localUrl, setLocalUrl] = useState('')
  useEffect(() => {
    if (!file || !fallback) return
    const href = URL.createObjectURL(file)
    setLocalUrl(href)
    return () => URL.revokeObjectURL(href)
  }, [file, fallback])

  if (fallback || !navigator.share || !navigator.canShare) {
    return <div>
      <a className="btn-secondary w-full" href={localUrl || url} download={file?.name || true}>
        <IconBook width={18} height={18} />{t('books.save')}
      </a>
      <p className="mt-1 text-xs" role="status">{t('books.help')}</p>
    </div>
  }

  return <div>
    <button type="button" className="btn-secondary w-full" disabled={busy}
      onClick={() => file ? share(file) : prepare()}>
      <IconBook width={18} height={18} />
      {t(busy ? 'books.busy' : file ? 'books.share' : 'books.send')}
    </button>
    {file && <p className="mt-1 text-xs" role="status">{t('books.choose')}</p>}
  </div>
}
