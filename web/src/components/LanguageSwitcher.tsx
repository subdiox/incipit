import { useI18n } from '@/i18n'
import { LANGUAGES, isLang } from '@/i18n/languages'

export function LanguageSwitcher() {
  const { preference, setLang, t } = useI18n()
  return (
    <select
      aria-label={t('nav.language')}
      value={preference}
      onChange={({ currentTarget }) => {
        const value = currentTarget.value
        if (value === '' || isLang(value)) setLang(value)
      }}
      className="max-w-full rounded-lg border border-ink-700 bg-ink-800 px-3 py-2 text-sm font-medium text-slate-200 focus-visible:outline-accent-500"
    >
      <option value="">{t('account.browserDefault')}</option>
      {LANGUAGES.map(({ value, label }) => (
        <option key={value} value={value} lang={value}>{label}</option>
      ))}
    </select>
  )
}
