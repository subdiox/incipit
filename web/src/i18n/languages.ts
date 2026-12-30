// Use the same canonical BCP 47 tags in account preferences and the iOS app.
// Names are autonyms so people can find their language from any other language.
export const LANGUAGES = [
  { value: 'en', label: 'English' },
  { value: 'ja', label: '日本語' },
  { value: 'zh-Hant', label: '繁體中文' },
  { value: 'zh-Hans', label: '简体中文' },
  { value: 'ko', label: '한국어' },
  { value: 'fr', label: 'Français' },
  { value: 'es', label: 'Español' },
  { value: 'de', label: 'Deutsch' },
  { value: 'pt-BR', label: 'Português (Brasil)' },
  { value: 'it', label: 'Italiano' },
  { value: 'id', label: 'Bahasa Indonesia' },
  { value: 'th', label: 'ไทย' },
  { value: 'ru', label: 'Русский' },
] as const

export type Lang = (typeof LANGUAGES)[number]['value']

export function isLang(value: unknown): value is Lang {
  return LANGUAGES.some((language) => language.value === value)
}

export function matchLanguage(preferences: readonly string[]): Lang {
  for (const tag of preferences) {
    try {
      const locale = new Intl.Locale(tag.replace(/_/g, '-'))
      if (locale.language === 'zh') {
        return locale.maximize().script === 'Hant' ? 'zh-Hant' : 'zh-Hans'
      }
      if (locale.language === 'pt') return 'pt-BR'
      if (isLang(locale.language)) return locale.language
    } catch {
      // Skip malformed tags and try the next preferred language.
    }
  }
  return 'en'
}
