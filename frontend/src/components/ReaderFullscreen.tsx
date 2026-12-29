import { useEffect, useState } from 'react'
import { useI18n } from '@/i18n'
import { IconFullscreen, IconFullscreenExit } from './icons'

export function useReaderFullscreen() {
  const { t } = useI18n()
  const [active, setActive] = useState(false)
  const supported = document.fullscreenEnabled &&
    typeof HTMLElement.prototype.requestFullscreen === 'function' &&
    typeof document.exitFullscreen === 'function'

  useEffect(() => {
    if (!supported) return
    const sync = () => setActive(!!document.fullscreenElement?.matches('[data-reader]'))
    function escape(event: KeyboardEvent) {
      if (event.key === 'Escape' && document.fullscreenElement) {
        event.stopImmediatePropagation()
      }
    }
    document.addEventListener('fullscreenchange', sync)
    window.addEventListener('keydown', escape, true)
    return () => {
      document.removeEventListener('fullscreenchange', sync)
      window.removeEventListener('keydown', escape, true)
    }
  }, [supported])

  if (!supported) return { active: false, button: null }

  const label = t(active ? 'reader.exitFullscreen' : 'reader.enterFullscreen')
  const button = (
    <button
      type="button"
      className="pointer-events-auto rounded-lg bg-black/40 p-2 text-slate-200 hover:bg-black/70"
      aria-label={label}
      title={label}
      onClick={event => {
        const root = event.currentTarget.closest<HTMLElement>('[data-reader]')
        if (!root) return
        const action = document.fullscreenElement ? document.exitFullscreen() : root.requestFullscreen()
        // Only fullscreenchange updates the UI if the browser grants the request.
        void action.catch(() => {})
      }}
    >
      {active ? <IconFullscreenExit /> : <IconFullscreen />}
    </button>
  )
  return { active, button }
}
