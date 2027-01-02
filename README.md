# Incipit

Incipit is a self-hosted reader for [Calibre](https://calibre-ebook.com/) libraries.
Read comics, ebooks, and PDFs in your browser, or pick up a comic where you left
off in the [native iOS app](ios/README.md).

Search by author, series, or tag. Share your library with other readers while
keeping separate shelves, favorites, and reading histories. Incipit supports
local accounts, LDAP, and reverse proxy authentication.

## Quick start with Docker Compose

```sh
git clone https://github.com/subdiox/incipit.git
cd incipit
mkdir -p library config
```

Before starting the server, check [docker-compose.yml](docker-compose.yml).

- **Library** — Leave `./library` empty to start fresh, or replace it in the
  volume mapping with the path to the Calibre folder containing `metadata.db`.
- **Permissions** — Set `user` (default `1000:1000`) to the library owner's UID
  and GID. This user also needs write access to `./config`, which stores
  accounts and reading progress.
- **Read-only mode** — Incipit writes directly to your library. If you also
  edit it in Calibre, set `INCIPIT_READONLY` to `"true"`.

```sh
docker compose up -d --build
```

Open [localhost:8080](http://localhost:8080) and create the first admin account.

## Reading options

| Client | What you can read |
| --- | --- |
| Browser | CBZ with single pages or spreads, reflowable EPUB, and PDF |
| [iPhone and iPad](ios/README.md) | CBZ with automatic spreads and progress sync across iOS and the web |
| OPDS readers | Downloads from `/opds` and CBZ page streaming via OPDS-PSE |

You can also upload, organize, and download CBR, MOBI, AZW3, FB2, and TXT files.

## Development

The Go server embeds the React app in a single binary. Install Go 1.26.3+,
Node.js 22.6+, npm, and Make, then run these commands from the repository root.

```sh
make web   # Build the React app for embedding
make run   # Build and start the Go server on port 8080
```

For live web updates, run `npm --prefix web run dev` in a second terminal.
Run `make test` for the Go tests and `npm --prefix web run test:i18n` to check
translations across both clients.

## License

The code is licensed under [MIT](LICENSE). The [iOS sample comic and artwork](ios/README.md#privacy-and-sample-artwork)
are from *Pepper&Carrot* © David Revoy, licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
