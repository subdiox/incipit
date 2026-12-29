import { useReaderFullscreen } from '@/components/ReaderFullscreen'
import { useEffect } from 'react'
import { mediaUrl } from '@/lib/api'
import { useI18n } from '@/i18n'
import { useCloseReader } from '@/lib/hooks'
import { IconClose } from '@/components/icons'

// PdfReader hands the file to the browser's built-in PDF viewer via an inline
// iframe — no extra dependency, full pagination/zoom/search for free.
export function PdfReader({ bookId, title }: { bookId: number; title: string }) {
  const { active, button } = useReaderFullscreen()
  const close = useCloseReader(bookId)
  const { t } = useI18n()

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') close()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [close])

  return (
    <div data-reader className="dark fixed inset-0 flex flex-col bg-ink-950">
      <div className={active
        ? 'absolute right-2 top-[calc(env(safe-area-inset-top)+0.5rem)] z-30 opacity-60 hover:opacity-100'
        : 'flex items-center gap-3 border-b border-ink-800 bg-ink-900 px-3 pb-2 pt-[calc(env(safe-area-inset-top)+0.5rem)]'}>
        {!active && (
          <>
            <button
              type="button"
              onClick={close}
              aria-label={t('reader.closeReader')}
              className="rounded-lg p-2 text-slate-200 transition-colors hover:bg-ink-700 hover:text-white"
            >
              <IconClose />
            </button>
            <p className="min-w-0 flex-1 truncate text-sm font-medium text-slate-200">{title}</p>
          </>
        )}
        {button}
      </div>
      <iframe
        title={title}
        src={mediaUrl.content(bookId)}
        className="w-full flex-1 border-0 bg-ink-800"
      />
    </div>
  )
}
