import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useLocation, useNavigate, useNavigationType, useSearchParams } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { api } from '@/lib/api'
import type { ReadingPosition } from '@/types'

/**
 * Close the reader by stepping *back* in history, so the entry that opened it
 * (the book detail, or wherever the user came from) is restored rather than a
 * fresh forward navigation being pushed — otherwise the browser/back button
 * would just re-open the reader. Falls back to the book detail (replacing the
 * reader entry) when the reader was deep-linked or the page was reloaded and
 * there's no in-app history to return to.
 */
export function useCloseReader(bookId: number): () => void {
  const navigate = useNavigate()
  const location = useLocation()
  return useCallback(() => {
    if (location.key !== 'default') navigate(-1)
    else navigate(`/books/${bookId}`, { replace: true })
  }, [navigate, location.key, bookId])
}

/**
 * Start each new page at the top. A client-side navigation only swaps the DOM,
 * so the document keeps whatever offset the previous page was scrolled to, and
 * tapping a tile halfway down the library dropped the reader halfway down the
 * next screen. Whether it showed depended on the destination: one briefly
 * shorter than the offset gets clamped back to the top by the browser, which is
 * why it looked intermittent and why it bites hardest on a phone, where the
 * narrow grid makes every page long enough to hold the offset.
 *
 * Only forward navigations are reset. Back/forward stays with the browser's own
 * scroll restoration, so returning to the list still lands on the row the reader
 * left off at — which the library's paging deliberately avoids fighting.
 */
export function useScrollToTopOnNavigate(): void {
  const { pathname, search } = useLocation()
  const navigationType = useNavigationType()
  useEffect(() => {
    // 'POP' also covers the first render, so a reloaded page keeps its position.
    if (navigationType === 'POP') return

    // Hold the top for a few frames rather than scrolling once. A single reset
    // races the browser: it re-clamps the carried-over offset to the new page's
    // height when that height is known, and on iOS scrolling is applied off the
    // main thread, so that can land *after* this effect has run and drag the
    // page back down. Re-asserting until the layout settles is what makes the
    // reset stick there.
    let stopped = false
    const stop = () => {
      stopped = true
    }
    // A real gesture always wins, so a reader who flicks immediately is not
    // fighting us for the next few frames.
    window.addEventListener('touchstart', stop, { passive: true })
    window.addEventListener('wheel', stop, { passive: true })
    window.addEventListener('keydown', stop)

    let frame = 0
    let raf = 0
    const pin = () => {
      if (stopped) return
      if (window.scrollY !== 0) window.scrollTo(0, 0)
      if (++frame < 20) raf = requestAnimationFrame(pin)
    }
    pin()

    return () => {
      stopped = true
      cancelAnimationFrame(raf)
      window.removeEventListener('touchstart', stop)
      window.removeEventListener('wheel', stop)
      window.removeEventListener('keydown', stop)
    }
    // The query string has to be part of the key, not just the path: drilling
    // into a series or an author from the library is a link to /?series=N on the
    // same route, and with series grouping on that tile is exactly what a reader
    // taps to open a book. Filters, sort and paging land here too, which is the
    // same answer — new results start at the top.
  }, [pathname, search, navigationType])
}

/**
 * The current user's unfinished reading positions as a bookId → position map,
 * from one shared fetch (so every thumbnail can show a progress bar cheaply).
 */
export function useReadingProgressMap(): Map<number, ReadingPosition> {
  const { data } = useQuery({ queryKey: ['me', 'progress'], queryFn: api.myProgress, staleTime: 30_000 })
  return useMemo(() => {
    const m = new Map<number, ReadingPosition>()
    for (const p of data ?? []) m.set(p.bookId, p)
    return m
  }, [data])
}

/**
 * URL-backed pagination: reads the `offset` query param and returns the derived
 * 1-based page plus a setter that scrolls to the top. Shared by the library-style
 * paged pages (rankings, recommendations).
 */
export function usePagedOffset(pageSize: number): { offset: number; currentPage: number; goToPage: (page: number) => void } {
  const [params, setParams] = useSearchParams()
  const offset = params.get('offset') ? Math.max(0, Number(params.get('offset'))) : 0
  const goToPage = (page: number) => {
    const next = new URLSearchParams(params)
    const off = (page - 1) * pageSize
    if (off > 0) next.set('offset', String(off))
    else next.delete('offset')
    setParams(next)
    window.scrollTo({ top: 0 })
  }
  return { offset, currentPage: Math.floor(offset / pageSize) + 1, goToPage }
}

/** The admin-configurable site title, defaulting to "Incipit" while loading. */
export function useSiteTitle(): string {
  const { data } = useQuery({ queryKey: ['site'], queryFn: api.site, staleTime: 300_000 })
  return data?.title || 'Incipit'
}

/** Whether the popularity ("favorites") feature is enabled for this library. */
export function usePopularityEnabled(): boolean {
  const { data } = useQuery({ queryKey: ['site'], queryFn: api.site, staleTime: 300_000 })
  return !!data?.popularity
}

/**
 * Whether reading-activity features (the "recently read" / "most viewed" sorts
 * and the detail-page view count) are enabled. Defaults to on while loading /
 * for older servers that don't send the flag.
 */
export function useReadingActivityEnabled(): boolean {
  const { data } = useQuery({ queryKey: ['site'], queryFn: api.site, staleTime: 300_000 })
  return data?.readingActivity !== false
}

/** Whether the ranking-lists feature is enabled for this library instance. */
export function useRankingsEnabled(): boolean {
  const { data } = useQuery({ queryKey: ['site'], queryFn: api.site, staleTime: 300_000 })
  return !!data?.rankings
}

/** Whether the personalized recommendations feature is enabled for this instance. */
export function useRecommendationsEnabled(): boolean {
  const { data } = useQuery({ queryKey: ['site'], queryFn: api.site, staleTime: 300_000 })
  return !!data?.recommendations
}

/** Debounce a rapidly-changing value. */
export function useDebounced<T>(value: T, delay = 300): T {
  const [debounced, setDebounced] = useState(value)
  useEffect(() => {
    const t = setTimeout(() => setDebounced(value), delay)
    return () => clearTimeout(t)
  }, [value, delay])
  return debounced
}

/** Stable callback ref that always points at the latest function. */
export function useLatest<T>(value: T) {
  const ref = useRef(value)
  ref.current = value
  return ref
}

/**
 * Persist a JSON-serializable value in localStorage. The setter mirrors
 * useState (value or updater) and writes through on every change. Reads are
 * lazy so the stored value (if any) wins over the initial value on mount.
 */
export function useLocalStorage<T>(
  key: string,
  initial: T,
): [T, (value: T | ((prev: T) => T)) => void] {
  const [value, setValue] = useState<T>(() => {
    try {
      const raw = localStorage.getItem(key)
      return raw != null ? (JSON.parse(raw) as T) : initial
    } catch {
      return initial
    }
  })

  const set = useCallback(
    (next: T | ((prev: T) => T)) => {
      setValue((prev) => {
        const resolved =
          typeof next === 'function' ? (next as (p: T) => T)(prev) : next
        try {
          localStorage.setItem(key, JSON.stringify(resolved))
        } catch {
          // ignore quota / unavailable storage
        }
        return resolved
      })
    },
    [key],
  )

  return [value, set]
}
