import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react'
import { useAuth } from '@/auth/AuthContext'
import { api } from '@/lib/api'
import { en, type TranslationKey } from './en'
import { isLang, matchLanguage, type Lang } from './languages'

type Dictionary = Record<TranslationKey, string>
type Preference = Lang | ''
type Messages = { lang: Lang; dict: Dictionary }

// English is also the fallback when a language chunk can't be fetched.
const loaders: Record<Lang, () => Promise<Dictionary>> = {
  en: async () => en,
  ja: async () => (await import('./ja')).ja,
  'zh-Hant': async () => (await import('./zh-Hant.json')).default,
  'zh-Hans': async () => (await import('./zh-Hans.json')).default,
  ko: async () => (await import('./ko.json')).default,
  fr: async () => (await import('./fr.json')).default,
  es: async () => (await import('./es.json')).default,
  de: async () => (await import('./de.json')).default,
  'pt-BR': async () => (await import('./pt-BR.json')).default,
  it: async () => (await import('./it.json')).default,
  id: async () => (await import('./id.json')).default,
  th: async () => (await import('./th.json')).default,
  ru: async () => (await import('./ru.json')).default,
}

const STORAGE_KEY = 'incipit.lang.chosen'

function savedPreference(): Preference {
  try {
    localStorage.removeItem('incipit.lang')
    const value = localStorage.getItem(STORAGE_KEY)
    if (isLang(value)) return value
  } catch {
    // Storage may be disabled.
  }
  return ''
}

function browserLanguage(): Lang {
  if (typeof navigator === 'undefined') return 'en'
  return matchLanguage(navigator.languages?.length ? navigator.languages : [navigator.language])
}

interface I18nValue {
  lang: Lang
  preference: Preference
  setLang: (language: Preference) => void
  t: (key: TranslationKey, vars?: Record<string, string | number>) => string
  bookCount: (count: number) => string
}

const I18nContext = createContext<I18nValue | undefined>(undefined)

export function I18nProvider({ children }: { children: ReactNode }) {
  const { user, setUser } = useAuth()
  const [preference, setPreference] = useState<Preference>(savedPreference)
  const [detected, setDetected] = useState(browserLanguage)
  const requested = preference || detected
  const [messages, setMessages] = useState<Messages | null>(null)

  useEffect(() => {
    const detect = () => setDetected(browserLanguage())
    window.addEventListener('languagechange', detect)
    return () => window.removeEventListener('languagechange', detect)
  }, [])

  // Keep a choice made at sign-in when the account has no saved preference.
  useEffect(() => {
    if (isLang(user?.language)) setPreference(user.language)
  }, [user?.language])

  useEffect(() => {
    try {
      if (preference) localStorage.setItem(STORAGE_KEY, preference)
      else localStorage.removeItem(STORAGE_KEY)
    } catch {
      // Keep the in-memory preference.
    }
  }, [preference])

  useEffect(() => {
    let current = true
    function apply(lang: Lang, dict: Dictionary) {
      if (!current) return
      document.documentElement.lang = lang
      setMessages({ lang, dict })
    }
    loaders[requested]().then((dict) => apply(requested, dict), () => apply('en', en))
    return () => { current = false }
  }, [requested])

  const setLang = useCallback(
    (next: Preference) => {
      setPreference(next)
      if (user && user.language !== next) {
        api.setLanguage(next).then(setUser).catch(() => {})
      }
    },
    [user, setUser],
  )

  const value = useMemo<I18nValue>(() => {
    const { lang, dict } = messages ?? { lang: 'en', dict: en }
    const numbers = new Intl.NumberFormat(lang)
    const plurals = new Intl.PluralRules(lang)
    const t: I18nValue['t'] = (key, vars) => {
      const text = dict[key] ?? en[key]
      if (!vars) return text
      return text.replace(/{{\s*(\w+)\s*}}/g, (token, name: string) => {
        const value = vars[name]
        return typeof value === 'number' ? numbers.format(value) : value ?? token
      })
    }
    function bookCount(count: number) {
      const plural = plurals.select(count)
      const key = plural === 'one' ? 'common.books_one' : plural === 'few' ? 'common.books_few' : 'common.books_other'
      return t(key, { count })
    }
    return { lang, preference, setLang, t, bookCount }
  }, [messages, preference, setLang])

  if (!messages) return null
  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>
}

// eslint-disable-next-line react-refresh/only-export-components
export function useI18n(): I18nValue {
  const ctx = useContext(I18nContext)
  if (!ctx) throw new Error('useI18n must be used within I18nProvider')
  return ctx
}
