import { useEffect, useState } from 'react'
import { useMutation } from '@tanstack/react-query'
import { api, ApiError } from '@/lib/api'
import { useI18n } from '@/i18n'
import type { KindleLinkPrompt, KindleStatus } from '@/types'
import { RegionPicker } from './KindleRegionPicker'
import { Spinner } from './Spinner'
import { IconCheck, IconClose, IconCopy, IconExternal } from './icons'

/**
 * Linking an Amazon account, shared by the account page and the send dialog.
 *
 * Amazon's TV-style code linking: show a code, the user types it at Amazon's
 * code page (on any device — a phone already signed in is the easy path), and
 * this polls until it has been entered. Nothing is copied back.
 */
export function KindleLink({
  status,
  onLinked,
  wide = false,
}: {
  status: KindleStatus
  onLinked: () => Promise<void> | void
  wide?: boolean // full-width buttons, for the narrow dialog
}) {
  const { t, lang } = useI18n()
  const [region, setRegion] = useState('')
  const [prompt, setPrompt] = useState<KindleLinkPrompt | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [copied, setCopied] = useState(false)

  const copy = async (text: string) => setCopied(await copyText(text))

  const regions = status.regions ?? []
  const chosen = region || status.defaultRegion

  const start = useMutation({
    mutationFn: () => api.kindleLinkStart(chosen),
    onSuccess: (p) => {
      setError(null)
      setPrompt(p)
      setCopied(false)
      // Copied up front so it can be pasted straight into Amazon's page.
      void copy(p.code)
    },
    onError: (e) => setError(message(e)),
  })

  // Poll while a code is on screen. The server answers polls inside Amazon's
  // interval itself, so the pace here only has to be roughly right.
  const code = prompt?.code
  useEffect(() => {
    if (!code) return
    let cancelled = false
    let timer: ReturnType<typeof setTimeout>
    const pollMs = (prompt?.interval || 5) * 1000
    const poll = async () => {
      try {
        const res = await api.kindleLinkPoll()
        if (cancelled) return
        if ('account' in res) {
          await onLinked()
          return
        }
        timer = setTimeout(poll, pollMs)
      } catch (e) {
        if (cancelled) return
        setError(message(e))
        setPrompt(null) // expired or failed: offer a fresh code
      }
    }
    timer = setTimeout(poll, pollMs)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [code])

  const btn = wide ? 'w-full' : ''

  return (
    <div className="space-y-3">
      <p className="text-sm text-slate-400">{t('kindle.linkIntro')}</p>
      {!prompt && <LinkScope />}
      {!prompt && (
        <>
          <RegionPicker
            regions={regions}
            region={chosen}
            setRegion={(r) => {
              setRegion(r)
              setError(null)
            }}
          />
          <button
            type="button"
            className={`btn-secondary ${btn}`}
            onClick={() => start.mutate()}
            disabled={start.isPending}
          >
            {start.isPending ? <Spinner /> : t('kindle.showCode')}
          </button>
        </>
      )}

      {prompt && (
        <div className="space-y-3">
          <p className="text-sm text-slate-300">{t('kindle.codeIntro', { site: prompt.url.replace(/^https:\/\/(www\.)?/, '') })}</p>
          <div className="flex items-stretch gap-2">
            <p className="flex-1 select-all rounded-lg bg-ink-800 py-3 text-center font-mono text-3xl tracking-[0.3em] text-slate-100">
              {prompt.code}
            </p>
            <button
              type="button"
              className="btn-secondary shrink-0 px-3"
              onClick={() => void copy(prompt.code)}
              aria-label={t('kindle.copyCode')}
            >
              {copied ? <IconCheck width={18} height={18} /> : <IconCopy width={18} height={18} />}
              <span className="text-sm">{t(copied ? 'kindle.copied' : 'kindle.copy')}</span>
            </button>
          </div>
          <button
            type="button"
            className={`btn-primary ${btn}`}
            onClick={() => window.open(prompt.url, '_blank', 'noopener,noreferrer')}
          >
            <IconExternal width={18} height={18} />
            {t('kindle.openCodePage')}
          </button>
          <div className="flex items-center gap-2 text-xs text-slate-400">
            <Spinner />
            <span>
              {t('kindle.codeWaiting')}
              {' '}
              {t('kindle.codeExpires', { time: clock(prompt.expiresAt, lang) })}
            </span>
          </div>
          <button type="button" className={`btn-secondary ${btn}`} onClick={() => setPrompt(null)}>
            {t('common.cancel')}
          </button>
        </div>
      )}


      {error && <p className="text-sm text-rose-400">{error}</p>}
    </div>
  )
}

/**
 * What linking grants, shown before anything is sent to Amazon. The worry it
 * answers is "can this server shop as me?": it cannot — registration asks
 * Amazon only for a device credential (mac_dms), never the password or the
 * web-session tokens and cookies that orders and payment run on. Keep the
 * wording to what is true of that credential and of what incipit calls.
 */
function LinkScope() {
  const { t } = useI18n()
  return (
    <div className="space-y-2 rounded-lg border border-ink-700 bg-ink-900/40 p-3 text-xs">
      <p className="font-medium text-slate-300">{t('kindle.scope.title')}</p>
      <ul className="space-y-1">
        {(['send', 'devices'] as const).map((k) => (
          <li key={k} className="flex gap-2 text-slate-300">
            <IconCheck width={14} height={14} className="mt-0.5 shrink-0 text-emerald-400" />
            {t(`kindle.scope.can.${k}`)}
          </li>
        ))}
        {(['shop', 'account', 'password'] as const).map((k) => (
          <li key={k} className="flex gap-2 text-slate-400">
            <IconClose width={14} height={14} className="mt-0.5 shrink-0 text-rose-400" />
            {t(`kindle.scope.cannot.${k}`)}
          </li>
        ))}
      </ul>
      <p className="text-slate-500">{t('kindle.scope.note')}</p>
    </div>
  )
}

// copyText copies to the clipboard, falling back to execCommand where the
// Clipboard API is missing (a server reached over plain http is not a secure
// context). Reports whether the copy took.
async function copyText(text: string): Promise<boolean> {
  try {
    if (navigator.clipboard) {
      await navigator.clipboard.writeText(text)
      return true
    }
  } catch {
    // fall through: e.g. the click's user activation lapsed while awaiting
  }
  const ta = document.createElement('textarea')
  ta.value = text
  ta.setAttribute('readonly', '')
  ta.style.position = 'fixed'
  ta.style.opacity = '0'
  document.body.appendChild(ta)
  ta.select()
  try {
    return document.execCommand('copy')
  } catch {
    return false
  } finally {
    ta.remove()
  }
}

function clock(iso: string, locale: string): string {
  return new Date(iso).toLocaleTimeString(locale, { hour: '2-digit', minute: '2-digit' })
}

function message(e: unknown): string {
  return e instanceof ApiError ? e.message : e instanceof Error ? e.message : String(e)
}
