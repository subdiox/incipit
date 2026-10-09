import { useI18n } from '@/i18n'
import type { KindleRegion } from '@/types'

/**
 * Which Amazon realm the account belongs to. Accounts do not cross realms — a
 * Japanese account does not exist on amazon.com — so the code has to be
 * requested from, and entered at, the account's own one.
 */
export function RegionPicker({
  regions,
  region,
  setRegion,
}: {
  regions: KindleRegion[]
  region: string
  setRegion: (v: string) => void
}) {
  const { t } = useI18n()
  if (regions.length < 2) return null
  return (
    <label className="block space-y-1">
      <span className="text-xs font-medium text-slate-400">{t('kindle.region')}</span>
      <select
        className="input w-full cursor-pointer"
        value={region}
        onChange={(e) => setRegion(e.target.value)}
      >
        {regions.map((r) => (
          <option key={r.code} value={r.code}>
            {r.label}
          </option>
        ))}
      </select>
      <span className="block text-xs text-slate-500">{t('kindle.regionHelp')}</span>
    </label>
  )
}
