import { useEffect, useState } from 'react'
import { useI18n } from '@/i18n'
import { IconFullscreen, IconFullscreenExit } from './icons'

export function useReaderFullscreen() {
  const { t } = useI18n()
  const [active, setActive] = useState(false)

  useEffect(() => {
    const sync = () => setActive(Boolean(document.fullscreenElement))
    function escape(event: KeyboardEvent) {
      if (active && event.key === 'Escape') {
        event.stopImmediatePropagation()
        if (!document.fullscreenElement) setActive(false)
      }
    }
    document.addEventListener('fullscreenchange', sync)
    window.addEventListener('keydown', escape, true)
    return () => {
      document.removeEventListener('fullscreenchange', sync)
      window.removeEventListener('keydown', escape, true)
    }
  }, [active])

  async function toggle(root: HTMLElement) {
    if (document.fullscreenElement) {
      await document.exitFullscreen().catch(() => setActive(!!document.fullscreenElement))
    } else if (active) {
      setActive(false)
    } else {
      if (document.fullscreenEnabled && root.requestFullscreen) {
        try {
          await root.requestFullscreen()
          return
        } catch {
          // Embedded browsers can reject a request even when the API exists.
        }
      }
      setActive(true)
    }
  }

  const label = t(active ? 'reader.exitFullscreen' : 'reader.enterFullscreen')
  const button = (
    <button
      type="button"
      className="pointer-events-auto rounded-lg bg-black/40 p-2 text-slate-200 hover:bg-black/70"
      aria-label={label}
      title={label}
      onClick={event => {
        const root = event.currentTarget.closest<HTMLElement>('[data-reader]')
        if (root) void toggle(root)
      }}
    >
      {active ? <IconFullscreenExit /> : <IconFullscreen />}
    </button>
  )
  return { active, button }
}
