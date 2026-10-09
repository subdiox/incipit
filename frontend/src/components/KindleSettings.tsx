import { useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useAuth } from '@/auth/AuthContext'
import { api, ApiError } from '@/lib/api'
import { useI18n } from '@/i18n'
import { Spinner } from './Spinner'
import { KindleLink } from './KindleLink'

/**
 * Account → Send to Kindle: link or unlink the Amazon account and choose which
 * device deliveries go to. Linking is also offered in SendToKindleModal (both
 * use KindleLink) so nobody is forced to come here first; this is the place to
 * change or revoke it.
 *
 * The whole card hides when the server has no encryption key, since there would
 * be nowhere safe to put the credential.
 */
export function KindleSettings() {
  const { t } = useI18n()
  const qc = useQueryClient()
  const { setUser } = useAuth()

  const [error, setError] = useState<string | null>(null)

  const status = useQuery({ queryKey: ['kindle-status'], queryFn: api.kindleStatus })

  const devices = useQuery({
    queryKey: ['kindle-devices'],
    queryFn: api.kindleDevices,
    enabled: status.data?.linked === true,
    staleTime: 5 * 60_000,
    retry: false,
  })

  const refresh = async () => {
    setUser(await api.me())
    await qc.invalidateQueries({ queryKey: ['kindle-status'] })
    await qc.invalidateQueries({ queryKey: ['kindle-devices'] })
  }

  const unlink = useMutation({
    mutationFn: api.kindleUnlink,
    onSuccess: refresh,
    onError: (e) => setError(t('kindle.unlinkFailed', { error: message(e) })),
  })

  const setDevice = useMutation({
    mutationFn: (serial: string) => api.setKindleDevice(serial),
    onSuccess: refresh,
    onError: (e) => setError(message(e)),
  })

  if (status.isLoading || !status.data?.enabled) return null
  const linked = status.data.linked

  return (
    <div className="card mt-6 divide-y divide-ink-800">
      <div className="px-5 py-4">
        <p className="text-sm font-medium text-slate-300">{t('kindle.accountTitle')}</p>
        <p className="mt-0.5 text-xs text-slate-500">{t('kindle.accountHelp')}</p>
      </div>

      {linked ? (
        <>
          <div className="flex flex-wrap items-center justify-between gap-4 px-5 py-4">
            <p className="text-sm text-slate-200">
              {status.data.account
                ? t('kindle.linked', { account: status.data.account })
                : t('kindle.linked', { account: 'Amazon' })}
            </p>
            <button
              type="button"
              className="btn-secondary"
              disabled={unlink.isPending}
              onClick={() => {
                if (window.confirm(t('kindle.unlinkConfirm'))) unlink.mutate()
              }}
            >
              {unlink.isPending ? <Spinner /> : t('kindle.unlink')}
            </button>
          </div>

          <div className="flex flex-wrap items-center justify-between gap-4 px-5 py-4">
            <div>
              <p className="text-sm font-medium text-slate-300">{t('kindle.device')}</p>
              <p className="mt-0.5 text-xs text-slate-500">{t('kindle.deviceHelp')}</p>
            </div>
            <select
              className="input w-auto cursor-pointer py-2 pr-8"
              value={status.data.device}
              disabled={setDevice.isPending || devices.isLoading}
              onChange={(e) => setDevice.mutate(e.target.value)}
              aria-label={t('kindle.device')}
            >
              <option value="">{t('kindle.deviceAll')}</option>
              {(devices.data ?? []).map((d) => (
                <option key={d.serial} value={d.serial}>
                  {d.name || d.serial}
                </option>
              ))}
            </select>
          </div>
        </>
      ) : (
        <div className="space-y-3 px-5 py-4">
          <p className="text-sm text-slate-400">{t('kindle.notLinked')}</p>
          <KindleLink status={status.data} onLinked={refresh} />
        </div>
      )}

      {error && <p className="px-5 py-3 text-sm text-rose-400">{error}</p>}
    </div>
  )
}

function message(e: unknown): string {
  return e instanceof ApiError ? e.message : e instanceof Error ? e.message : String(e)
}
