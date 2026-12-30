import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { en } from '../src/i18n/en.ts'
import { ja } from '../src/i18n/ja.ts'
import { LANGUAGES, matchLanguage } from '../src/i18n/languages.ts'

const tags = LANGUAGES.map(({ value }) => value).sort()
const json = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), 'utf8'))

test('language negotiation respects script, region, preference order and fallback', () => {
  for (const tag of tags) assert.equal(matchLanguage([tag]), tag)
  for (const tag of ['zh-TW', 'zh-HK', 'zh_MO', 'zh-Hant-CN']) {
    assert.equal(matchLanguage([tag]), 'zh-Hant')
  }
  for (const tag of ['zh', 'zh-SG', 'zh-CN', 'zh-Hans-TW']) {
    assert.equal(matchLanguage([tag]), 'zh-Hans')
  }
  assert.equal(matchLanguage(['invalid tag', 'fi-FI', 'pt-PT', 'es']), 'pt-BR')
  assert.equal(matchLanguage(['es-MX', 'ja-JP']), 'es')
  assert.equal(matchLanguage(['in-ID']), 'id')
  assert.equal(matchLanguage(['fi-FI']), 'en')
})

const tokens = (value, pattern) => (value.match(pattern) ?? []).sort()
for (const tag of tags) {
  test('Web messages and interpolation in ' + tag, () => {
    const dict = tag === 'en' ? en : tag === 'ja' ? ja : json('../src/i18n/' + tag + '.json')
    assert.deepEqual(Object.keys(dict).sort(), Object.keys(en).sort())
    for (const [id, text] of Object.entries(dict)) {
      assert.ok(text.trim(), id)
      assert.deepEqual(tokens(text, /{{\w+}}/g), tokens(en[id], /{{\w+}}/g), id)
      assert.doesNotMatch(text.replace(/{{\w+}}/g, ''), /[{}]/, id)
    }
  })
}

const forms = (entry) => entry.stringUnit ? [entry] : Object.values(entry.variations.plural)
for (const name of ['Localizable', 'InfoPlist']) {
  test('iOS ' + name + ' IDs, languages and format arguments', () => {
    const catalog = json('../../ios/Incipit/' + name + '.xcstrings')
    assert.equal(catalog.sourceLanguage, 'en')
    for (const [id, { localizations }] of Object.entries(catalog.strings)) {
      if (name === 'Localizable') assert.match(id, /^[a-z]\w*(?:\.[a-z]\w*)+$/)
      assert.deepEqual(Object.keys(localizations).sort(), tags, id)
      const pattern = /%(?:\d+\$@|lld)/g
      const expected = tokens(forms(localizations.en)[0].stringUnit.value, pattern)
      for (const [tag, entry] of Object.entries(localizations)) {
        for (const { stringUnit } of forms(entry)) {
          const message = tag + '/' + id
          assert.ok(stringUnit.value.trim(), message)
          assert.deepEqual(tokens(stringUnit.value, pattern), expected, message)
          assert.doesNotMatch(stringUnit.value.replace(pattern, ''), /[%{}]/, message)
        }
      }
    }
  })
}
