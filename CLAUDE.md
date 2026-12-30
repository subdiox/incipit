# CLAUDE.md — Incipit

Lightweight, modern, single-binary server for Calibre libraries. Comics (CBZ) are
the deepest-supported format — reader, per-user progress, auto-cover, OPDS-PSE —
with in-browser readers for EPUB and PDF too; any format can be stored/served.
Clean-room reimplementation (MIT) — reads the Calibre *format*, not its source.

## Architecture
- **Single container**: Go binary with the React SPA embedded via `web/web.go` (`//go:embed all:dist`). No Node at runtime.
- **Two separate SQLite databases — never mix them**:
  - `metadata.db` (Calibre's, under `INCIPIT_LIBRARY`): the portable library. Accessed by `internal/calibre`. **Never run schema migrations against it.**
  - `app.db` (under `INCIPIT_CONFIG`): Incipit's own state (users, sessions, shelves, reading progress, CBZ page-list cache). Owned by `internal/appdb`, has its own migrator.
- SQLite driver is `modernc.org/sqlite` (pure Go, CGO-free → static binary / scratch image).

## Critical gotcha: Calibre's custom SQL functions
Calibre's triggers call application-defined SQL functions. Writing to `metadata.db`
with a plain driver fails with `no such function: title_sort`. We register Go
implementations globally in `internal/calibre/sqlfuncs.go`:
- `title_sort(title)` — moves a leading article: "The Hobbit" → "Hobbit, The".
- `author_to_author_sort(name)` — "First Last" → "Last, First".
- `uuid4()` — random v4 UUID for `books.uuid`.
Registration is via `sqlite.MustRegister[Deterministic]ScalarFunction` (global to all connections opened afterward), guarded by a `sync.Once`. The embedded `schema.sql` includes the `books_insert_trg` / `books_update_trg` / `books_delete_trg` triggers that exercise these.

## Read path performance (`internal/calibre/adapter.go`)
A 300k-book library is where listing queries either work or fall off a cliff, and the cliff is steep — the two rules below were worth ~100x on a real library.
- **Category filters are `b.id IN (SELECT book FROM <link> WHERE <cat>=?)`, never correlated `EXISTS`.** The EXISTS form reads better but makes the planner SCAN all of `books` (via a covering index, in *sort* order) and probe the link table once per book: work proportional to the whole library, every probe a random read. The IN form drives from the category index instead and touches only matching books. Measured: 48s → 1s for one tag filter on 300k books. `buildFilters` and the search clause both follow this; negative filters (exclude-tag, not-in-series) stay `NOT EXISTS`, since a negative can't drive a scan anyway.
- **Both databases open with a 256 MiB page cache** (`INCIPIT_DB_CACHE_MB`, 0 = SQLite's stock 2 MiB), and the pool is capped at 8 connections because the cache is per-connection. SQLite's default is far too small once the file is hundreds of MB, and the miss cost depends on where the library lives — on ZFS with lz4 and a 128K recordsize, every 4K page miss decompresses a 128K record.
- Deployments accumulate b-tree fragmentation as books are added; `VACUUM` on metadata.db is worth ~2-3x on large filters and is the right first move when listings get slow again.

## Write path invariants (`internal/calibre/write.go`)
- **Single serialized writer** (`writeMu` mutex) + WAL + busy_timeout. Incipit assumes it's the primary accessor (like calibre-web); `INCIPIT_READONLY=true` to share with desktop Calibre.
- Folder layout `Author/Title (id)/`; files named `Title - Author.<ext>`; cover is `cover.jpg`; `metadata.opf` is written for round-trip safety.
- Title/author edits **move the folder and rename files** (`relocateBook`), updating `books.path` and `data.name`, with FS rollback if the tx fails.
- Path components are sanitized + truncated (`path.go`, `maxComponent`).

## CBZ reader (`internal/reader`)
- `Pages()` opens the ZIP and reads only the **central directory** (not the archive contents); pages are sorted with a **natural** comparator (`natsort.go`) so `page2 < page10`.
- Single pages are extracted on demand; `?w=` resizes via `disintegration/imaging` (pure Go) and caches JPEGs on disk keyed by `(path, entry, width, mtime)`.
- Page-list is cached in `app.db` (`page_cache`), invalidated by CBZ mtime/size.

## Metadata fetch (`internal/metadata`)
- Clean-room Go port of the original Python "ookamura" uploader: scrapes **コミックシーモア (cmoa.jp)** public HTML (via `goquery`, pure Go) to enrich an upload from its (file)name — authors, publisher, pubdate, comments, tags, rating, official cover.
- Genre filtering (`GenreChoices`, the single source of truth; frontend mirrors the keys) avoids matching a same-named work in the wrong category. `"comic"` fans out across manga genres and takes the first hit; `"all"` is unfiltered.
- `Fetch()` distinguishes **transport failure (`ErrFetch`)** from **no match (`nil, nil`)** — 404 is cmoa's "no result in this genre", so the search step tolerates it and tries the next genre.
- Rating is stored on Calibre's ×2 scale (4.5 stars → 9). Cover is downloaded from cmoa and re-encoded JPEG, overriding the CBZ first-page cover (falls back to it on failure).
- Wired into upload via `handleAddBook` form fields `fetchMeta`/`genre`/`metaAdd`/`metaExclude`; a no-match still uploads (filename metadata) and sets the `X-Metadata-Matched: false` response header. Genres are served at `GET /api/metadata/genres`. The calibre-web-specific cover color-correction LUT was intentionally **not** ported (incipit does no ImageMagick transform).

## Send to Kindle (`internal/kindle` + `internal/sendtokindle`)
Delivers a book to a user's Kindle over Amazon's Send to Kindle service.
`internal/sendtokindle` is our own clean-room client (no third-party dep); it
replaced `github.com/cyrgim/stk`, whose desktop-only identity could not reach
amazon.co.jp. **Unofficial and reverse-engineered** — Amazon publishes no API
and can break this without notice. Treat a sudden wave of failures as that, not
as a regression here. `internal/kindle` is the incipit-facing wrapper (manager,
jobs, encryption, EPUB conversion); `internal/sendtokindle` is the protocol.
- **One identity, two realms.** Every request presents the **Kindle for Android
  app** (`deviceType A3VNNDO1I14V03`, read from the 8.157 Play build). A
  `Marketplace` only says which realm the account lives in: `Global`
  (`api.amazon.com`, code page `amazon.com/a/code`) or `Japan`
  (`api.amazon.co.jp`, `amazon.co.jp/a/code`). Accounts do not cross realms — a
  Japanese account does not exist on amazon.com — so the user must pick theirs.
  Delivery (`kd.amazon.com/import/*`) and deregistration
  (`firs-ta-g7g.amazon.com`) are shared; the signed credential says whose.
- **Linking is by code, not by a browser redirect.** `NewCodePair` asks
  `/auth/create/codepair` (the TV-style "enter this code" flow, carried by the
  Android app's sign-in library) for a short public code and a secret private
  code; the page shows the public code and polls `POST /me/kindle/link/poll`
  while the user enters it on any device. `/auth/register` with
  `auth_data.code_pair` then returns the Device Credential (ADP token + RSA
  key). It answers **401 Unauthorized while the code is still waiting** and
  **400 InvalidToken once it has lapsed** (600 s) — `codePairError` maps these
  to `ErrPending` / `ErrCodeExpired`, and nothing else may be read as
  "pending". `Manager.PollLink` answers polls inside Amazon's interval itself,
  which also keeps two tabs from redeeming one code twice (two devices). The
  private code stays server-side (`Manager.pending`, until the code expires).
  An earlier PKCE sign-in with a pasted redirect URL was dropped for this: it
  needed a different client identity per realm (the desktop app's on .com is
  not registered on co.jp) and a copy-paste step on every link.
- **Only `mac_dms` is requested at registration.** The Android app also asks for
  a bearer token and website cookies, which reach the whole web account (orders,
  payment); we never use them, so Amazon is not asked to mint them. The link UI
  (`LinkScope` in `KindleLink.tsx`) tells users exactly this; keep its claims to
  what is true of that credential.
- The credential is stored **AES-256-GCM encrypted** in `users.kindle_cred`,
  keyed by `kindle.key` under `ConfigDir` (generated on first run, 0600, never in
  the repo or the image; `INCIPIT_KINDLE_KEY` overrides). Losing the key costs a
  re-link.
- **ADP request signing.** The `X-ADP-Request-Digest` is PKCS#1 v1.5 over a
  **bare** SHA-256 digest (no ASN.1 DigestInfo prefix — `crypto.Hash(0)`, not
  `crypto.SHA256`, or Amazon rejects it), signing
  `method\npath\ndate\nbody\nadpToken`.
- **Delivery must look like the app's share target, or Amazon silently drops
  it.** `clientInfo.appName` is a fixed enum (`S2KAndroid`), not the package
  name registration reports (`com.amazon.kindle` there; the enum rejects it with
  HTTP 400). `documentMetadata.outputFormat` is `YJ` (KFX) for everything but
  PDF — `MOBI` is the app's choice for web pages only, and an EPUB sent with it
  is accepted and never arrives. `inputFormat` is the lowercase extension and
  `crc32` the file's real CRC32. Success is `statusCode == 0` in the JSON, not
  HTTP 200 alone.
- **Kindle does not read CBZ**, so the conversion is the feature. `BuildEPUB`
  writes an EPUB 3 with `rendition:layout=pre-paginated`, one SVG-wrapped page
  per XHTML document sized to the page's own pixels, and
  **`page-progression-direction="rtl"` on `<spine>`** — the attribute is valid
  *only* there, never on `<package>`. That alone is not enough for Amazon:
  the legacy `<meta name="primary-writing-mode" content="horizontal-rl">` /
  `book-type=comic` pair is what its converter actually reads to pick the comic
  presentation. Page order comes from `reader.Pages()` so the EPUB agrees with
  the in-browser reader's natural sort.
- **Already-sized JPEGs are copied through, not re-encoded** (`renderPage`
  checks `image.DecodeConfig`, a header read). Re-encoding them was both slower
  and *larger* — these archives are saved below the quality we would pick, so a
  second generation only loses. Measured on a real 425-page volume: 5.7s/46 MB
  re-encoding vs **231ms/33 MB** passing through.
- **Amazon's upload limit is 200 MB.** `Manager.convert` rebuilds smaller when a
  book overshoots, in two steps that deliberately sacrifice quality before
  resolution (small lettering is what resolution buys): recompress at q72 at full
  size, then 1200px + q70 + grayscale. Measured on a 132 MB/276-page book:
  134 → 85.5 → 56.1 MB.
- Deliveries run as goroutines capped at 2 (each saturates a core), with state in
  `kindle_jobs` rather than memory so the UI can reattach after a reload;
  `ResetStaleJobs` at boot fails whatever a restart orphaned. Sending is gated on
  `can_download` — it takes the book off the server by another route.

## Auth (`internal/auth`)
- Local: argon2id PHC-encoded hashes. Sessions: server-side tokens in `app.db`, httpOnly SameSite cookie.
- **CSRF**: double-submit. Server sets a readable `incipit_csrf` cookie = HMAC(session-seed, secret); mutations must echo it in `X-CSRF-Token`. Enforced in `csrfProtect` for unsafe methods only.
- LDAP and reverse-proxy are behind the `ExternalAuthenticator` interface so login logic is unit-testable without a live server.
- HTTP Basic is accepted as a fallback in `authenticate()` so OPDS clients reuse `/api` cover/download URLs.

## Testing
- No Calibre CLI in this environment, so round-trip is verified against the embedded clean-room schema fixture (`go test ./internal/calibre` adds/edits/deletes and checks folders, files, OPF, cascade).
- `internal/httpapi/httpapi_test.go` is a full-stack httptest run (setup → login → multipart CBZ upload w/ auto cover → list → page render → progress → edit → shelves → admin → OPDS → CSRF/auth enforcement).
- Headless gate: `make test` == `go test ./...`. Frontend gate: `npm --prefix web run build` + `go build ./...` (embed must compile).

## Conventions
- Swift/Apple notes do NOT apply here (this is a Go + TS web project).
- Commit trailer: `Co-Authored-By: Claude Opus 4.8 (1M context) <noreply@anthropic.com>`.
