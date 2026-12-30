// Prefix marking a cmoa category/genre tag (e.g. "ジャンル:少年マンガ"). Mirrors
// metadata.CategoryTagPrefix on the backend.
export const GENRE_TAG_PREFIX = 'ジャンル:'

// sortTagNames orders tag names the way Calibre returns a book's tags after a
// save (ORDER BY name), so the enrich comparison columns line up left/right.
// SQLite's default (BINARY) collation matches JS code-point order for the BMP.
export function sortTagNames(names: string[]): string[] {
  return [...names].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))
}

export function formatBytes(bytes: number, locale: string): string {
  if (!bytes) return '0 B'
  const units = ['B', 'KB', 'MB', 'GB']
  const i = Math.min(Math.floor(Math.log(bytes) / Math.log(1024)), units.length - 1)
  const value = bytes / Math.pow(1024, i)
  const digits = value >= 10 || i === 0 ? 0 : 1
  return `${value.toLocaleString(locale, { minimumFractionDigits: digits, maximumFractionDigits: digits })} ${units[i]}`
}

export function formatDate(value: string | undefined, locale: string): string {
  if (!value) return ''
  const d = new Date(value)
  if (Number.isNaN(d.getTime())) return ''
  // Calibre uses 0101-01-01 (year 101) as an "unset" sentinel for dates; treat
  // any implausibly-old year as unset.
  if (d.getFullYear() < 1000) return ''
  return d.toLocaleDateString(locale, { year: 'numeric', month: 'short', day: 'numeric' })
}

// A YYYY-MM-DD value for <input type="date">, or '' when the date is unset or
// Calibre's 0101-01-01 sentinel, so the field shows blank instead of year 101.
export function dateInputValue(value?: string): string {
  if (!value) return ''
  const d = new Date(value)
  if (Number.isNaN(d.getTime()) || d.getFullYear() < 1000) return ''
  return value.slice(0, 10)
}

// Joined author names, or '' when there are none (callers supply a localized
// fallback such as "Unknown author").
export function authorNames(authors: { name: string }[]): string {
  return authors.map((a) => a.name).join(', ')
}

const languageNames = new Map<string, Intl.DisplayNames>()

export function languageLabel(code: string, locale: string): string {
  if (!code) return ''
  try {
    let names = languageNames.get(locale)
    if (!names) {
      names = new Intl.DisplayNames(locale, { type: 'language' })
      languageNames.set(locale, names)
    }
    return names.of(code) ?? code
  } catch {
    return code
  }
}
