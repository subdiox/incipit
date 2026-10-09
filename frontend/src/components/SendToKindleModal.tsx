import { useEffect, useState } from 'react'
import { useMutation, useQuery } from '@tanstack/react-query'
import { useAuth } from '@/auth/AuthContext'
import { api, ApiError } from '@/lib/api'
import { useI18n } from '@/i18n'
import type { Book, KindleJob } from '@/types'
import { Modal } from './Modal'
import { KindleLink } from './KindleLink'
import { Spinner } from './Spinner'

// How often an in-flight job is polled. Converting a volume takes tens of
// seconds, so this is about keeping the progress bar alive, not precision.
const POLL_MS = 1500

/**
 * Send to Kindle, start to finish, in one dialog.
 *
 * Linking is folded in rather than pushed off to the account page: the first
 * time someone presses "Send to Kindle" they are told what is needed and can
 * finish without losing the book they were trying to send. Once an account is
 * linked the dialog opens straight into the delivery.
 */
export function SendToKindleModal({ book, open, onClose }: { book: Book; open: boolean; onClose: () => void }) {
  const { t } = useI18n()
  const { user, setUser } = useAuth()

  // Set once linking finishes here; the status query is not refetched, and the
  // auto-send below keys off `linked`, so this alone starts the delivery.
  const [justLinked, setJustLinked] = useState(false)
  const [jobId, setJobId] = useState<number | null>(null)
  const [error, setError] = useState<string | null>(null)

  const status = useQuery({
    queryKey: ['kindle-status'],
    queryFn: api.kindleStatus,
    enabled: open,
    staleTime: 30_000,
  })

  const send = useMutation({
    mutationFn: () => api.sendToKindle(book.id),
    onSuccess: (job) => {
      setError(null)
      setJobId(job.id)
    },
    onError: (e) => setError(t('kindle.sendFailed', { error: message(e) })),
  })

  const job = useQuery({
    queryKey: ['kindle-job', jobId],
    queryFn: () => api.kindleJob(jobId as number),
    enabled: open && jobId !== null,
    refetchInterval: (q) => {
      const d = q.state.data as KindleJob | undefined
      return d && (d.status === 'done' || d.status === 'failed') ? false : POLL_MS
    },
  })

  const linked = justLinked || (status.data?.linked ?? user?.kindleLinked ?? false)
  const enabled = status.data?.enabled ?? true

  // A linked account needs no dialog work: start the delivery as soon as the
  // dialog opens, so the common case is genuinely one click.
  useEffect(() => {
    if (!open || !status.isSuccess || !enabled || !linked) return
    if (jobId !== null || send.isPending) return
    send.mutate()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, status.isSuccess, enabled, linked])

  // Reset between openings so a second send does not show the first's result.
  useEffect(() => {
    if (open) return
    setJobId(null)
    setError(null)
    setJustLinked(false)
    send.reset()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  const current = job.data
  const busy = send.isPending || (current != null && !isFinished(current))

  return (
    <Modal open={open} onClose={onClose} title={t('kindle.title')}>
      <div className="space-y-4">
        <p className="text-sm text-slate-300">{t('kindle.sendingBook', { title: book.title })}</p>

        {!enabled && <p className="text-sm text-amber-300">{t('kindle.unavailable')}</p>}

        {enabled && status.isLoading && (
          <div className="flex justify-center py-6">
            <Spinner />
          </div>
        )}

        {enabled && status.isSuccess && !linked && (
          <KindleLink
            status={status.data}
            onLinked={async () => {
              // Refresh the account so the rest of the UI knows a Kindle is linked.
              setUser(await api.me())
              setJustLinked(true)
            }}
            wide
          />
        )}

        {enabled && linked && <JobProgress job={current} starting={send.isPending} />}

        {error && <p className="text-sm text-rose-400">{error}</p>}

        <p className="text-xs text-slate-500">{t('kindle.convertNote')}</p>

        <div className="flex justify-end gap-2 pt-1">
          {current?.status === 'failed' && (
            <button
              type="button"
              className="btn-secondary"
              onClick={() => {
                setJobId(null)
                send.mutate()
              }}
            >
              {t('kindle.sendAgain')}
            </button>
          )}
          <button type="button" className="btn-primary" onClick={onClose} disabled={busy && !current}>
            {t('kindle.close')}
          </button>
        </div>
      </div>
    </Modal>
  )
}

function JobProgress({ job, starting }: { job: KindleJob | undefined; starting: boolean }) {
  const { t } = useI18n()
  if (!job) {
    return (
      <div className="flex items-center gap-3 text-sm text-slate-300">
        {starting && <Spinner />}
        <span>{t('kindle.status.pending')}</span>
      </div>
    )
  }
  if (job.status === 'done') {
    return <p className="text-sm text-emerald-400">{t('kindle.status.done')}</p>
  }
  if (job.status === 'failed') {
    return <p className="text-sm text-rose-400">{t('kindle.status.failed', { error: job.error })}</p>
  }

  const label =
    job.status === 'uploading'
      ? t('kindle.status.uploading')
      : job.pagesTotal > 0
        ? t('kindle.status.convertingPages', { done: job.pagesDone, total: job.pagesTotal })
        : t(job.status === 'converting' ? 'kindle.status.converting' : 'kindle.status.pending')

  const pct =
    job.status === 'uploading' ? 100 : job.pagesTotal > 0 ? Math.round((job.pagesDone / job.pagesTotal) * 100) : 0

  return (
    <div className="space-y-2">
      <div className="flex items-center gap-3 text-sm text-slate-300">
        <Spinner />
        <span>{label}</span>
      </div>
      <div className="h-1.5 w-full overflow-hidden rounded-full bg-ink-700">
        <div
          className="h-full rounded-full bg-accent-600 transition-[width] duration-500"
          style={{ width: `${Math.max(pct, 4)}%` }}
        />
      </div>
    </div>
  )
}

function isFinished(j: KindleJob): boolean {
  return j.status === 'done' || j.status === 'failed'
}

function message(e: unknown): string {
  return e instanceof ApiError ? e.message : e instanceof Error ? e.message : String(e)
}
