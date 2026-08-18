import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
  type PointerEvent as ReactPointerEvent,
  type TouchEvent as ReactTouchEvent,
} from 'react'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { api, mediaUrl } from '@/lib/api'
import type { Progress } from '@/types'
import { useI18n } from '@/i18n'
import { useCloseReader } from '@/lib/hooks'
import { Spinner } from '@/components/Spinner'
import {
  useReaderSettings,
  visiblePages,
  type ReaderSettings,
} from '@/lib/readerSettings'
import {
  IconChevronLeft,
  IconChevronRight,
  IconClose,
  IconFitHeight,
  IconFitWidth,
  IconFullscreen,
  IconFullscreenExit,
  IconSettings,
  IconSinglePage,
  IconSpread,
} from '@/components/icons'

/** Hard ceiling for the pinch zoom, in multiples of the fitted page. */
const MAX_ZOOM = 6

export function CbzReader({ bookId }: { bookId: number }) {
  const close = useCloseReader(bookId)
  const { t } = useI18n()
  const qc = useQueryClient()

  const [settings, updateSettings] = useReaderSettings()
  const [page, setPage] = useState(0)
  const [chromeVisible, setChromeVisible] = useState(true)
  const [settingsOpen, setSettingsOpen] = useState(false)
  const [loadedPages, setLoadedPages] = useState<Record<number, boolean>>({})
  const [isFullscreen, setIsFullscreen] = useState(false)
  const containerRef = useRef<HTMLDivElement>(null)
  const restoredRef = useRef(false)
  const saveTimer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const hideChromeTimer = useRef<ReturnType<typeof setTimeout> | null>(null)

  const { data: pagesData, isLoading, isError } = useQuery({
    queryKey: ['pages', bookId],
    queryFn: () => api.pages(bookId),
    enabled: Number.isFinite(bookId),
  })

  const { data: progress } = useQuery({
    queryKey: ['progress', bookId],
    queryFn: () => api.progress(bookId).catch(() => null),
    enabled: Number.isFinite(bookId),
    staleTime: Infinity,
  })

  const total = pagesData?.count ?? 0

  // The pages currently on screen (1 in single layout, 1–2 in spread), in
  // ascending order regardless of binding direction.
  const view = useMemo(
    () => visiblePages(page, total, settings),
    [page, total, settings],
  )
  const first = view[0] ?? 0
  const last = view[view.length - 1] ?? 0
  const isSpread = view.length > 1

  // Progress is normally saved as the leading page (so resume lands on the same
  // spread). But on the final spread the leading page is total-2, which never
  // trips the "read to the end" check (page >= total-1). When the last page is
  // on screen, save the last page index instead so completion is detected.
  const savePage = total > 0 && last >= total - 1 ? total - 1 : first

  // Keep the anchor normalised to the start of its spread so toggling layout /
  // saving progress always works off the leading page index.
  useEffect(() => {
    if (total && page !== first) setPage(first)
  }, [page, first, total])

  const forward = useCallback(() => {
    setPage((p) => {
      const v = visiblePages(p, total, settings)
      const end = v[v.length - 1] ?? p
      return end < total - 1 ? end + 1 : p
    })
  }, [total, settings])

  const backward = useCallback(() => {
    setPage((p) => {
      const v = visiblePages(p, total, settings)
      const start = v[0] ?? p
      return start > 0 ? start - 1 : p
    })
  }, [total, settings])

  // Physical left/right depend on binding direction: right-bound (manga) turns
  // pages leftward, so the left side advances.
  const rtl = settings.direction === 'rtl'
  const onLeft = rtl ? forward : backward
  const onRight = rtl ? backward : forward
  const canForward = last < total - 1
  const canBackward = first > 0
  const canLeft = rtl ? canForward : canBackward
  const canRight = rtl ? canBackward : canForward

  // The bottom progress bar doubles as a scrubber: click or drag along it to
  // jump to that page. The mapping respects binding direction (RTL fills from
  // the right, so the left end is the last page).
  const barRef = useRef<HTMLDivElement>(null)
  const scrubbing = useRef(false)
  const [isScrubbing, setIsScrubbing] = useState(false)
  const pageFromClientX = useCallback(
    (clientX: number) => {
      const el = barRef.current
      if (!el || total <= 0) return 0
      const rect = el.getBoundingClientRect()
      const r = Math.min(1, Math.max(0, (clientX - rect.left) / rect.width))
      const idx = Math.round((rtl ? 1 - r : r) * (total - 1))
      return Math.min(total - 1, Math.max(0, idx))
    },
    [total, rtl],
  )
  const onScrubDown = useCallback(
    (e: ReactPointerEvent) => {
      scrubbing.current = true
      setIsScrubbing(true)
      e.currentTarget.setPointerCapture(e.pointerId)
      setPage(pageFromClientX(e.clientX))
    },
    [pageFromClientX],
  )
  const onScrubMove = useCallback(
    (e: ReactPointerEvent) => {
      if (scrubbing.current) setPage(pageFromClientX(e.clientX))
    },
    [pageFromClientX],
  )
  const onScrubUp = useCallback((e: ReactPointerEvent) => {
    scrubbing.current = false
    setIsScrubbing(false)
    try {
      e.currentTarget.releasePointerCapture(e.pointerId)
    } catch {
      /* pointer already released */
    }
  }, [])

  // ---- Pinch to zoom ----
  // The reader sets touch-action: none so nothing scrolls or rubber-bands under
  // the tap zones — which also means Safari's own pinch gesture never reaches
  // it. So the zoom lives here: two fingers scale the page around their
  // midpoint, one finger drags whatever is off-screen into view, and each page
  // turn starts back at 1x.
  const stageRef = useRef<HTMLDivElement>(null)
  const contentRef = useRef<HTMLDivElement>(null)
  const [zoom, setZoom] = useState({ scale: 1, x: 0, y: 0 })
  const zoomRef = useRef(zoom)
  zoomRef.current = zoom
  // A touch gesture is driving the transform: follow the fingers exactly (the
  // easing below is only for the snap back to 1x).
  const [gesturing, setGesturing] = useState(false)

  // How far the page may be dragged on each axis: half of what sticks out of
  // the stage, or 0 when it fits (that axis stays centred). Measured from the
  // <img> elements, whose layout size a CSS transform doesn't affect — so this
  // also covers a fit-width page that is already taller than the screen at 1x.
  const overhang = useCallback((scale: number) => {
    const stage = stageRef.current
    const content = contentRef.current
    if (!stage || !content) return { x: 0, y: 0 }
    const imgs = Array.from(content.querySelectorAll('img'))
    const w = imgs.reduce((sum, img) => sum + img.offsetWidth, 0) || content.offsetWidth
    const h =
      imgs.reduce((max, img) => Math.max(max, img.offsetHeight), 0) || content.offsetHeight
    return {
      x: Math.max(0, (w * scale - stage.clientWidth) / 2),
      y: Math.max(0, (h * scale - stage.clientHeight) / 2),
    }
  }, [])

  const clampZoom = useCallback(
    (z: { scale: number; x: number; y: number }) => {
      const scale = Math.min(MAX_ZOOM, Math.max(1, z.scale))
      const max = overhang(scale)
      return {
        scale,
        x: Math.min(max.x, Math.max(-max.x, z.x)),
        y: Math.min(max.y, Math.max(-max.y, z.y)),
      }
    },
    [overhang],
  )

  const stagePoint = useCallback((clientX: number, clientY: number) => {
    const r = stageRef.current?.getBoundingClientRect()
    if (!r) return { x: 0, y: 0 }
    return { x: clientX - (r.left + r.width / 2), y: clientY - (r.top + r.height / 2) }
  }, [])

  // Scale about a point (in stage-centre coordinates) so that whatever sits
  // under it stays under it: the content point there is (p - offset) / scale,
  // which must still map to p once the scale changes by k.
  const zoomAt = useCallback(
    (
      next: number,
      p: { x: number; y: number },
      from: { scale: number; x: number; y: number },
    ) => {
      const k = Math.min(MAX_ZOOM, Math.max(1, next)) / from.scale
      setZoom(
        clampZoom({
          scale: from.scale * k,
          x: p.x - k * (p.x - from.x),
          y: p.y - k * (p.y - from.y),
        }),
      )
    },
    [clampZoom],
  )

  // Back to 1x whenever the pages on screen (or their sizing) change: a zoom is
  // about one spot on one page, and carrying it over lands somewhere arbitrary.
  useEffect(() => {
    setZoom({ scale: 1, x: 0, y: 0 })
  }, [first, last, settings.fit, settings.layout])

  // Trackpad pinch / ctrl+wheel on desktop. Registered natively because it must
  // be non-passive: without preventDefault the browser zooms the whole document
  // on top of us.
  useEffect(() => {
    const el = containerRef.current
    if (!el) return
    const onWheel = (e: WheelEvent) => {
      if (!e.ctrlKey) return
      e.preventDefault()
      const z = zoomRef.current
      zoomAt(z.scale * Math.exp(-e.deltaY / 180), stagePoint(e.clientX, e.clientY), z)
    }
    el.addEventListener('wheel', onWheel, { passive: false })
    return () => el.removeEventListener('wheel', onWheel)
  }, [zoomAt, stagePoint])

  // Swipe navigation. A horizontal swipe turns the page (respecting binding
  // direction, like the tap zones); swipedRef suppresses the tap-zone click that
  // the browser synthesizes at the end of the swipe. A pinch, and a drag that
  // actually moved the page, set it too — a gesture that zoomed or panned must
  // never also turn the page.
  const touchStartRef = useRef<{ x: number; y: number } | null>(null)
  const swipedRef = useRef(false)
  const pinchRef = useRef<{
    dist: number
    mid: { x: number; y: number }
    from: { scale: number; x: number; y: number }
  } | null>(null)
  const panRef = useRef<{ x: number; y: number; ox: number; oy: number } | null>(null)

  const onTouchStart = useCallback(
    (e: ReactTouchEvent) => {
      if (e.touches.length >= 2) {
        const [a, b] = [e.touches[0], e.touches[1]]
        pinchRef.current = {
          dist: Math.max(1, Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY)),
          mid: stagePoint((a.clientX + b.clientX) / 2, (a.clientY + b.clientY) / 2),
          from: zoomRef.current,
        }
        panRef.current = null
        touchStartRef.current = null
        swipedRef.current = true
        setGesturing(true)
        return
      }
      swipedRef.current = false
      pinchRef.current = null
      const t = e.touches[0]
      touchStartRef.current =
        e.touches.length === 1 ? { x: t.clientX, y: t.clientY } : null
      const max = overhang(zoomRef.current.scale)
      panRef.current =
        e.touches.length === 1 && (max.x > 0 || max.y > 0)
          ? { x: t.clientX, y: t.clientY, ox: zoomRef.current.x, oy: zoomRef.current.y }
          : null
      if (panRef.current) setGesturing(true)
    },
    [overhang, stagePoint],
  )

  const onTouchMove = useCallback(
    (e: ReactTouchEvent) => {
      const pinch = pinchRef.current
      if (pinch && e.touches.length >= 2) {
        const [a, b] = [e.touches[0], e.touches[1]]
        const dist = Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY)
        zoomAt((pinch.from.scale * dist) / pinch.dist, pinch.mid, pinch.from)
        return
      }
      // One finger lifted mid-pinch: carry on as a pan rather than freezing the
      // page until both are up.
      if (pinch && e.touches.length === 1) {
        pinchRef.current = null
        panRef.current = {
          x: e.touches[0].clientX,
          y: e.touches[0].clientY,
          ox: zoomRef.current.x,
          oy: zoomRef.current.y,
        }
      }
      const pan = panRef.current
      if (!pan || e.touches.length !== 1) return
      const dx = e.touches[0].clientX - pan.x
      const dy = e.touches[0].clientY - pan.y
      const next = clampZoom({ scale: zoomRef.current.scale, x: pan.ox + dx, y: pan.oy + dy })
      // Nothing moved (the page is already against that edge, e.g. a sideways
      // drag on an unzoomed fit-width page): leave it to the swipe handler.
      if (next.x === zoomRef.current.x && next.y === zoomRef.current.y) return
      if (Math.abs(dx) > 6 || Math.abs(dy) > 6) swipedRef.current = true
      setZoom(next)
    },
    [clampZoom, zoomAt],
  )

  const onTouchEnd = useCallback(
    (e: ReactTouchEvent) => {
      const pinched = !!pinchRef.current
      if (e.touches.length === 0) {
        pinchRef.current = null
        panRef.current = null
        setGesturing(false)
      }
      const start = touchStartRef.current
      touchStartRef.current = null
      // A pinch back down to (about) 1x snaps to a centred, unzoomed page; a
      // pinch never turns one.
      if (pinched) {
        if (zoomRef.current.scale <= 1.02) setZoom({ scale: 1, x: 0, y: 0 })
        return
      }
      // Zoomed in, one finger pans instead of turning the page.
      if (!start || zoomRef.current.scale > 1 || e.changedTouches.length === 0) return
      const dx = e.changedTouches[0].clientX - start.x
      const dy = e.changedTouches[0].clientY - start.y
      if (Math.abs(dx) > 45 && Math.abs(dx) > Math.abs(dy) * 1.3) {
        swipedRef.current = true
        if (dx < 0) onRight()
        else onLeft()
      }
    },
    [onLeft, onRight],
  )

  // An interrupted gesture (a call, the app switcher) leaves no touchend.
  const onTouchCancel = useCallback(() => {
    const pinched = !!pinchRef.current
    pinchRef.current = null
    panRef.current = null
    touchStartRef.current = null
    setGesturing(false)
    if (pinched && zoomRef.current.scale <= 1.02) setZoom({ scale: 1, x: 0, y: 0 })
  }, [])

  // Wraps a tap-zone handler so it no-ops when the gesture was a swipe.
  const tapNav = (fn: () => void) => () => {
    if (swipedRef.current) {
      swipedRef.current = false
      return
    }
    fn()
  }

  // Lock document scroll while the reader is open so the viewport can't drift or
  // rubber-band on mobile.
  useEffect(() => {
    const html = document.documentElement
    const prevOverflow = document.body.style.overflow
    const prevOverscroll = html.style.overscrollBehavior
    document.body.style.overflow = 'hidden'
    html.style.overscrollBehavior = 'none'
    return () => {
      document.body.style.overflow = prevOverflow
      html.style.overscrollBehavior = prevOverscroll
    }
  }, [])

  // Restore reading position once, after both pages + progress have loaded. A
  // finished book (saved on the last page) restarts from the beginning instead —
  // reopening it means re-reading, matching the "read from start" affordance.
  useEffect(() => {
    if (restoredRef.current || !pagesData) return
    if (progress === undefined) return // progress query still pending
    restoredRef.current = true
    if (progress && progress.page > 0 && progress.page < total - 1) {
      setPage(progress.page)
    }
  }, [pagesData, progress, total])

  // Progress save when the leading page changes. The local query cache is
  // updated immediately so the detail page reflects the new position the instant
  // the reader closes; the server write is debounced. Latest values are mirrored
  // into refs so the unmount flush below can persist a position that changed
  // within the debounce window (e.g. closing right after a page turn).
  const savePageRef = useRef(savePage)
  const totalRef = useRef(total)
  savePageRef.current = savePage
  totalRef.current = total
  useEffect(() => {
    // Don't persist page 0 (the start): it isn't a meaningful resume position,
    // and it would wipe a finished book's state the instant it's reopened to
    // "read from start" before the reader actually advances.
    if (!total || !restoredRef.current || savePage <= 0) return
    const p: Progress = {
      bookId,
      format: 'CBZ',
      page: savePage,
      totalPages: total,
      updatedAt: new Date().toISOString(),
    }
    qc.setQueryData(['progress', bookId], p)
    if (saveTimer.current) clearTimeout(saveTimer.current)
    saveTimer.current = setTimeout(() => {
      api.saveProgress(bookId, savePage, total).catch(() => {})
    }, 800)
    return () => {
      if (saveTimer.current) clearTimeout(saveTimer.current)
    }
  }, [savePage, total, bookId, qc])

  // Flush the latest position to the server on close/unmount, covering a page
  // turn made within the debounce window or an exit via the browser back button.
  useEffect(() => {
    return () => {
      if (saveTimer.current) clearTimeout(saveTimer.current)
      if (totalRef.current && restoredRef.current && savePageRef.current > 0) {
        api.saveProgress(bookId, savePageRef.current, totalRef.current).catch(() => {})
      }
    }
  }, [bookId])

  // Loaded state is keyed by page index and kept across view changes: a page
  // that has loaded once stays loaded, so toggling to a spread (which keeps the
  // already-shown <img> element mounted, so it never re-fires onLoad) doesn't
  // leave the spinner hanging. Pages not yet in the map gate the spinner.
  const preloadRef = useRef<HTMLImageElement[]>([])
  const markLoaded = useCallback((n: number) => {
    setLoadedPages((prev) => (prev[n] ? prev : { ...prev, [n]: true }))
  }, [])
  const allLoaded = view.every((n) => loadedPages[n])

  // Preload nearby pages — several ahead in reading order plus a couple behind.
  // Once a preloaded page is decoded we mark it loaded, so when it's shown the
  // <img> mounts at full opacity instead of fading in from the black background
  // (which is what made turns flicker despite the cache being warm).
  useEffect(() => {
    if (!total) return
    const targets = [first - 2, first - 1, last + 1, last + 2, last + 3, last + 4]
    for (const n of targets) {
      if (n < 0 || n >= total || loadedPages[n]) continue
      const img = new Image()
      // Mark the page loaded once decoded so it later mounts at full opacity
      // instead of fading in from black. Keep a reference (below) — an
      // unreferenced Image can be GC'd before onload fires.
      img.onload = () => markLoaded(n)
      img.src = mediaUrl.page(bookId, n)
      preloadRef.current.push(img)
    }
    if (preloadRef.current.length > 16) {
      preloadRef.current.splice(0, preloadRef.current.length - 16)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [first, last, total, bookId])

  // Keyboard navigation (reading order for space/page keys; physical for arrows).
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        if (settingsOpen) setSettingsOpen(false)
        else close()
        return
      }
      if (e.key === 'ArrowRight') {
        e.preventDefault()
        onRight()
      } else if (e.key === 'ArrowLeft') {
        e.preventDefault()
        onLeft()
      } else if (e.key === ' ' || e.key === 'PageDown') {
        e.preventDefault()
        forward()
      } else if (e.key === 'PageUp') {
        e.preventDefault()
        backward()
      }
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onLeft, onRight, forward, backward, close, settingsOpen])

  // Auto-hide chrome after inactivity (kept open while the settings panel is).
  const revealChrome = useCallback(() => {
    setChromeVisible(true)
    if (hideChromeTimer.current) clearTimeout(hideChromeTimer.current)
    if (!settingsOpen) {
      hideChromeTimer.current = setTimeout(() => setChromeVisible(false), 2800)
    }
  }, [settingsOpen])

  useEffect(() => {
    revealChrome()
    return () => {
      if (hideChromeTimer.current) clearTimeout(hideChromeTimer.current)
    }
  }, [revealChrome])

  // Center tap toggles the UI chrome (and cancels any pending auto-hide).
  const toggleChrome = useCallback(() => {
    if (hideChromeTimer.current) clearTimeout(hideChromeTimer.current)
    setChromeVisible((v) => !v)
  }, [])

  // Fullscreen mode. Track the browser's fullscreen state so the button icon and
  // ours stay in sync even when the user exits via Esc.
  useEffect(() => {
    const sync = () => setIsFullscreen(!!document.fullscreenElement)
    document.addEventListener('fullscreenchange', sync)
    return () => document.removeEventListener('fullscreenchange', sync)
  }, [])

  const fullscreenSupported =
    typeof document !== 'undefined' && !!document.fullscreenEnabled
  const toggleFullscreen = useCallback(() => {
    if (document.fullscreenElement) {
      document.exitFullscreen?.().catch(() => {})
    } else {
      containerRef.current?.requestFullscreen?.().catch(() => {})
    }
  }, [])

  // Display order: right-bound shows the higher page number on the left.
  const displayPages = rtl ? [...view].reverse() : view

  const imgClass = useMemo(() => {
    if (!isSpread) {
      return settings.fit === 'height'
        ? 'max-h-full w-auto'
        : 'h-auto w-full max-w-[1100px]'
    }
    // Spread: fit each half so the pair always fits the viewport height; width
    // mode fills the width and may scroll vertically.
    return settings.fit === 'height'
      ? 'max-h-full w-auto max-w-[50%] object-contain'
      : 'h-auto w-1/2 object-contain'
  }, [isSpread, settings.fit])

  if (isLoading)
    return (
      <div className="flex h-screen items-center justify-center bg-black">
        <Spinner className="h-8 w-8 text-accent-400" />
      </div>
    )

  if (isError || total === 0)
    return (
      <div className="flex h-screen flex-col items-center justify-center gap-4 bg-black text-center">
        <p className="text-slate-400">{t('reader.unableToLoad')}</p>
        <button className="btn-secondary" onClick={close}>
          {t('reader.backToDetails')}
        </button>
      </div>
    )

  const pageLabel = isSpread
    ? `${first + 1}–${last + 1} / ${total}`
    : `${first + 1} / ${total}`

  return (
    <div
      ref={containerRef}
      // fixed inset-0 pins the reader to the actual viewport (not 100vh, which
      // drifts under the mobile URL bar); touch-none + overscroll-none stop the
      // page from scrolling/rubber-banding — the touch handlers below own every
      // gesture, including the pinch zoom. Cursor auto-hides with the chrome.
      className={`dark fixed inset-0 select-none touch-none overflow-hidden overscroll-none bg-black [-webkit-tap-highlight-color:transparent] ${
        chromeVisible ? '' : 'cursor-none [&_*]:cursor-none'
      }`}
      // Only a real mouse reveals chrome on move; touch taps must not (they would
      // fight the center-tap toggle via a synthesized mousemove).
      onPointerMove={(e) => {
        if (e.pointerType === 'mouse') revealChrome()
      }}
      onTouchStart={onTouchStart}
      onTouchMove={onTouchMove}
      onTouchEnd={onTouchEnd}
      onTouchCancel={onTouchCancel}
    >
      {/* Top bar */}
      <div
        className={`pointer-events-none absolute inset-x-0 top-0 z-20 flex items-center justify-between bg-gradient-to-b from-black/80 to-transparent px-4 py-3 transition-opacity duration-300 ${
          chromeVisible ? 'opacity-100' : 'opacity-0'
        }`}
      >
        <button
          type="button"
          onClick={close}
          className="pointer-events-auto rounded-lg bg-black/40 p-2 text-slate-200 backdrop-blur transition-colors hover:bg-black/70 hover:text-white"
          aria-label={t('reader.closeReader')}
        >
          <IconClose />
        </button>
        <div className="pointer-events-auto rounded-full bg-black/40 px-4 py-1.5 text-sm font-medium text-slate-200 backdrop-blur">
          {pageLabel}
        </div>
        <div className="flex items-center gap-2">
          {fullscreenSupported && (
            <button
              type="button"
              onClick={toggleFullscreen}
              className="pointer-events-auto rounded-lg bg-black/40 p-2 text-slate-200 backdrop-blur transition-colors hover:bg-black/70 hover:text-white"
              aria-label={isFullscreen ? t('reader.exitFullscreen') : t('reader.enterFullscreen')}
              title={isFullscreen ? t('reader.exitFullscreen') : t('reader.enterFullscreen')}
            >
              {isFullscreen ? <IconFullscreenExit /> : <IconFullscreen />}
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              setSettingsOpen((o) => !o)
              setChromeVisible(true)
            }}
            className={`pointer-events-auto rounded-lg p-2 backdrop-blur transition-colors ${
              settingsOpen
                ? 'bg-accent-600 text-onaccent'
                : 'bg-black/40 text-slate-200 hover:bg-black/70 hover:text-white'
            }`}
            aria-label={t('reader.settings')}
            title={t('reader.settings')}
          >
            <IconSettings />
          </button>
        </div>
      </div>

      {/* Settings panel + click-away backdrop */}
      {settingsOpen && (
        <>
          <button
            type="button"
            className="absolute inset-0 z-30 cursor-default"
            aria-label={t('reader.closeSettings')}
            onClick={() => setSettingsOpen(false)}
          />
          <ReaderSettingsPanel settings={settings} onChange={updateSettings} />
        </>
      )}

      {/* Page image(s). The pinch transform sits on an inner wrapper so the
          chrome and the tap zones keep their screen positions while the page
          scales under them. */}
      <div
        ref={stageRef}
        className="flex h-full w-full items-center justify-center overflow-auto"
      >
        {!allLoaded && (
          <div className="absolute inset-0 flex items-center justify-center">
            <Spinner className="h-7 w-7 text-accent-400" />
          </div>
        )}
        <div
          ref={contentRef}
          className="flex h-full w-full items-center justify-center"
          style={{
            transform: `translate3d(${zoom.x}px, ${zoom.y}px, 0) scale(${zoom.scale})`,
            transition: gesturing ? 'none' : 'transform 140ms ease-out',
            willChange: zoom.scale > 1 ? 'transform' : undefined,
          }}
        >
          {displayPages.map((n) => (
            <img
              key={n}
              src={mediaUrl.page(bookId, n)}
              alt={`Page ${n + 1}`}
              onLoad={() => markLoaded(n)}
              onError={() => markLoaded(n)}
              className={`object-contain transition-opacity duration-200 ${imgClass} ${
                loadedPages[n] ? 'opacity-100' : 'opacity-0'
              }`}
              draggable={false}
            />
          ))}
        </div>
      </div>

      {/* Tap/swipe navigation halves. touch-none keeps the browser from scrolling
          when a touch lands here; horizontal swipes are handled on the container.
          tapNav ignores the click a swipe would otherwise synthesize. */}
      <button
        type="button"
        onClick={tapNav(onLeft)}
        disabled={!canLeft}
        className="absolute inset-y-0 left-0 z-10 w-[35%] touch-none cursor-w-resize outline-none focus:outline-none disabled:cursor-default"
        aria-label={rtl ? t('reader.nextPage') : t('reader.prevPage')}
      />
      <button
        type="button"
        onClick={tapNav(onRight)}
        disabled={!canRight}
        className="absolute inset-y-0 right-0 z-10 w-[35%] touch-none cursor-e-resize outline-none focus:outline-none disabled:cursor-default"
        aria-label={rtl ? t('reader.prevPage') : t('reader.nextPage')}
      />
      {/* Center tap toggles the UI chrome (top bar / arrows / progress). */}
      <button
        type="button"
        onClick={tapNav(toggleChrome)}
        className="absolute inset-y-0 left-[35%] right-[35%] z-10 touch-none cursor-default outline-none focus:outline-none"
        aria-label={t('reader.toggleUi')}
      />

      {/* On-screen prev/next (physical sides). Hidden on touch-sized screens —
          the left/right tap zones above handle page turns there. */}
      <div
        className={`pointer-events-none absolute inset-y-0 left-0 z-20 hidden items-center pl-3 transition-opacity duration-300 sm:flex ${
          chromeVisible && canLeft ? 'opacity-100' : 'opacity-0'
        }`}
      >
        <button
          type="button"
          onClick={onLeft}
          className="pointer-events-auto rounded-full bg-black/50 p-3 text-white backdrop-blur transition-colors hover:bg-black/80"
          aria-label={rtl ? t('reader.nextPage') : t('reader.prevPage')}
        >
          <IconChevronLeft width={24} height={24} />
        </button>
      </div>
      <div
        className={`pointer-events-none absolute inset-y-0 right-0 z-20 hidden items-center pr-3 transition-opacity duration-300 sm:flex ${
          chromeVisible && canRight ? 'opacity-100' : 'opacity-0'
        }`}
      >
        <button
          type="button"
          onClick={onRight}
          className="pointer-events-auto rounded-full bg-black/50 p-3 text-white backdrop-blur transition-colors hover:bg-black/80"
          aria-label={rtl ? t('reader.prevPage') : t('reader.nextPage')}
        >
          <IconChevronRight width={24} height={24} />
        </button>
      </div>

      {/* Bottom progress bar — also a scrubber: click or drag to jump to a page.
          A tall transparent strip gives an easy grab area over the thin bar. */}
      <div
        ref={barRef}
        onPointerDown={onScrubDown}
        onPointerMove={onScrubMove}
        onPointerUp={onScrubUp}
        onPointerCancel={onScrubUp}
        role="slider"
        aria-label={t('reader.seek')}
        aria-valuemin={1}
        aria-valuemax={total}
        aria-valuenow={last + 1}
        className={`absolute inset-x-0 bottom-0 z-30 flex h-6 touch-none items-end transition-opacity duration-300 ${
          chromeVisible ? 'cursor-pointer opacity-100' : 'pointer-events-none opacity-0'
        }`}
      >
        <div className="relative h-1 w-full bg-ink-800">
          <div
            className={`h-full bg-accent-500 ${rtl ? 'ml-auto' : ''}`}
            style={{ width: `${((last + 1) / total) * 100}%` }}
          />
          {/* Handle shown only while actively dragging. */}
          <div
            className={`pointer-events-none absolute top-1/2 h-3.5 w-3.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-accent-400 shadow ring-2 ring-black/50 transition-opacity duration-150 ${
              isScrubbing ? 'opacity-100' : 'opacity-0'
            }`}
            style={{ left: `${(rtl ? 1 - (last + 1) / total : (last + 1) / total) * 100}%` }}
          />
        </div>
      </div>
    </div>
  )
}

// ---- Settings panel ----

function ReaderSettingsPanel({
  settings,
  onChange,
}: {
  settings: ReaderSettings
  onChange: (patch: Partial<ReaderSettings>) => void
}) {
  const { t } = useI18n()
  return (
    <div className="absolute right-3 top-16 z-40 w-72 animate-fade-in rounded-2xl border border-ink-700 bg-ink-900/95 p-4 text-slate-200 shadow-soft backdrop-blur">
      <div className="space-y-4">
        <Field label={t('reader.binding')}>
          <Seg active={settings.direction === 'rtl'} onClick={() => onChange({ direction: 'rtl' })}>
            {t('reader.bindingRight')}
          </Seg>
          <Seg active={settings.direction === 'ltr'} onClick={() => onChange({ direction: 'ltr' })}>
            {t('reader.bindingLeft')}
          </Seg>
        </Field>

        <Field label={t('reader.layout')}>
          <Seg
            active={settings.layout === 'single'}
            onClick={() => onChange({ layout: 'single' })}
            icon={<IconSinglePage width={18} height={18} />}
          >
            {t('reader.layoutSingle')}
          </Seg>
          <Seg
            active={settings.layout === 'spread'}
            onClick={() => onChange({ layout: 'spread' })}
            icon={<IconSpread width={18} height={18} />}
          >
            {t('reader.layoutSpread')}
          </Seg>
        </Field>

        {settings.layout === 'spread' && (
          <button
            type="button"
            onClick={() => onChange({ coverAlone: !settings.coverAlone })}
            className="flex w-full items-center justify-between rounded-lg bg-ink-800 px-3 py-2 text-sm text-slate-300 transition-colors hover:bg-ink-700"
          >
            <span>{t('reader.coverAlone')}</span>
            <span
              className={`flex h-5 w-9 items-center rounded-full px-0.5 transition-colors ${
                settings.coverAlone ? 'bg-accent-600' : 'bg-ink-600'
              }`}
            >
              <span
                className={`h-4 w-4 rounded-full bg-white shadow transition-transform ${
                  settings.coverAlone ? 'translate-x-4' : ''
                }`}
              />
            </span>
          </button>
        )}

        <Field label={t('reader.fit')}>
          <Seg
            active={settings.fit === 'height'}
            onClick={() => onChange({ fit: 'height' })}
            icon={<IconFitHeight width={18} height={18} />}
          >
            {t('reader.fitHeight')}
          </Seg>
          <Seg
            active={settings.fit === 'width'}
            onClick={() => onChange({ fit: 'width' })}
            icon={<IconFitWidth width={18} height={18} />}
          >
            {t('reader.fitWidth')}
          </Seg>
        </Field>
      </div>
    </div>
  )
}

function Field({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="space-y-1.5">
      <div className="text-xs font-medium uppercase tracking-wide text-slate-400">
        {label}
      </div>
      <div className="flex gap-1.5">{children}</div>
    </div>
  )
}

function Seg({
  active,
  onClick,
  icon,
  children,
}: {
  active: boolean
  onClick: () => void
  icon?: ReactNode
  children: ReactNode
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`flex flex-1 items-center justify-center gap-1.5 rounded-lg px-3 py-2 text-sm font-medium transition-colors ${
        active
          ? 'bg-accent-600 text-onaccent'
          : 'bg-ink-800 text-slate-300 hover:bg-ink-700 hover:text-white'
      }`}
    >
      {icon}
      {children}
    </button>
  )
}
