# Run shelf and the web app in a container

One image holds shelf (the Native AOT executable with `vec0.so`) and the web app ([web.md](web.md)). The app starts shelf itself, for the interactive calls and for the jobs.

## Build

```sh
docker build --build-arg VERSION=$(git describe --tags) -t shelf .
```

The first stage builds shelf without Node.js. The second builds the release of the app; Node.js runs there only for `npm ci` of the reader libraries. The last stage is `debian:trixie-slim` with the libraries that shelf and the Erlang runtime load (`libfontconfig1`, `libicu76`, `libstdc++6`, `openssl`, `libncurses6`) and runs as user `10001`.

## Layout

| Path | Content |
|---|---|
| `/app/shelf` | the shelf executable (`vec0.so` next to it) |
| `/app/web` | the release of the web app |
| `/library` (volume) | the books, `.shelf/index.db`, the installed models |
| `/config` (volume) | `shelf/config.toml` (shelf), `shelf-web/config.toml` (the app) |

`XDG_CONFIG_HOME=/config`, so shelf reads `/config/shelf/config.toml`. The app listens on port 4000 on `0.0.0.0`, so it needs a token. `GET /healthz` answers `ok` and is the health check of the image.

## Run

```sh
# once: make the library (the folder must belong to UID 10001, or use a named volume)
mkdir -p books && sudo chown 10001 books
docker run --rm --entrypoint /app/shelf -v "$PWD/books:/library" shelf init /library

docker run -d -p 127.0.0.1:4000:4000 \
  -e SHELF_WEB_TOKEN=$(openssl rand -hex 16) \
  -e SECRET_KEY_BASE=$(openssl rand -base64 48) \
  -v "$PWD/books:/library" shelf
```

Open `http://127.0.0.1:4000/?token=…` once; the cookie keeps you signed in. Import from the Tools page (a path inside the container, for example a second volume `-v ~/incoming:/in:ro` and the path `/in`) or with the command line:

```sh
docker run --rm --entrypoint /app/shelf -v "$PWD/books:/library" -v ~/incoming:/in:ro shelf import /in --library /library
```

## Compose

`compose.yaml` does the same. Put `SHELF_WEB_TOKEN` and `SECRET_KEY_BASE` in `.env` (both are required), then:

```sh
SHELF_VERSION=$(git describe --tags) docker compose up -d --build
docker compose run --rm --entrypoint /app/shelf shelf init /library     # once
```

The port is bound to `127.0.0.1`; use `"4000:4000"` in the file for access from the network, behind a TLS proxy. The files `config/shelf.toml` and `config/shelf-web.toml` can be mounted read-only (see the comments in the file).

## Settings

Every setting of the app has an environment variable (the table in [web.md](web.md)); the image sets `SHELF_BINARY`, `SHELF_LIBRARY`, `SHELF_WEB_BIND` and `SHELF_WEB_PORT`. A reindex needs memory for the index; the embeddings need about 1.3 GB while the model is loaded.

## Backup and updates

Back up the volume `/library` as in [howto-backup.md](howto-backup.md). Stop the container for a backup that includes `index.db`. An update is a new image over the same volumes; the index is migrated on the first start of shelf.
