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

## Behind a proxy (nginx)

The app speaks plain HTTP. For a name like `shelf.home.lindien.de`, put a proxy in front. The examples use plain HTTP; with TLS use `https://` in the address and `listen 443 ssl` in nginx. Two things must be right:

1. **The app must know the address of the site.** Set `SHELF_WEB_PUBLIC_URL=http://shelf.home.lindien.de` (or `server.public_url` in `/config/shelf-web/config.toml`). The app then builds its links with that host and accepts the socket of a page only from that origin. Without it the app checks the origin against the address of the request, which is the proxy's, and the pages load but the live part (every click) does not connect.
2. **The proxy must pass the host name and the WebSocket, and must not limit uploads.** `Host` must stay the name of the site; the connection upgrade is needed for `/live`; an upload ("New work", "Add file") can be up to 2 GiB; a job page keeps its socket open for a long time.

### nginx-proxy (`nginxproxy/nginx-proxy`)

`compose.proxy.yaml` is an override for this setup: no published port, `VIRTUAL_HOST` and `VIRTUAL_PORT`, the network of the proxy.

```sh
# .env, in addition to SHELF_WEB_TOKEN and SECRET_KEY_BASE
SHELF_WEB_PUBLIC_URL=http://shelf.home.lindien.de
PROXY_NETWORK=proxy            # the network that the proxy container is in: docker network ls

docker compose -f compose.yaml -f compose.proxy.yaml up -d --build
```

nginx-proxy passes `Host` and upgrades WebSockets by itself. Raise the body limit for this host with a file `shelf.home.lindien.de` in the `vhost.d` folder of the proxy (mounted at `/etc/nginx/vhost.d`):

```nginx
client_max_body_size 2g;
proxy_request_buffering off;    # stream uploads instead of spooling them to disk
proxy_read_timeout 3600s;       # the socket of a page stays open
proxy_send_timeout 3600s;
```

Reload the proxy afterwards (`docker exec <proxy> nginx -s reload`). TLS is optional and the proxy's business (a certificate for the name, for example from `acme-companion`); then set `SHELF_WEB_PUBLIC_URL` to the `https://` address.

### Plain nginx

```nginx
server {
    listen 80;                                       # with TLS: listen 443 ssl; plus ssl_certificate and ssl_certificate_key
    server_name shelf.home.lindien.de;

    client_max_body_size 2g;
    proxy_request_buffering off;

    location / {
        proxy_pass http://127.0.0.1:4000;          # or http://shelf:4000 in the same Docker network
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }
}
```

Keep the token: the proxy does not replace it. Without TLS the token and the session cookie cross the network in clear text; use this in a trusted network only. The session cookie is not marked `Secure`.

## Settings

Every setting of the app has an environment variable (the table in [web.md](web.md)); the image sets `SHELF_BINARY`, `SHELF_LIBRARY`, `SHELF_WEB_BIND` and `SHELF_WEB_PORT`. For "Send to Kindle", set `SHELF_WEB_KINDLE_ADDRESS`, `SHELF_WEB_KINDLE_FROM` and `SHELF_WEB_SMTP_*` (with compose: in `.env`; see [web.md](web.md#send-to-kindle)). A reindex needs memory for the index; the embeddings need about 1.3 GB while the model is loaded.

## Backup and updates

Back up the volume `/library` as in [howto-backup.md](howto-backup.md). Stop the container for a backup that includes `index.db`. An update is a new image over the same volumes; the index is migrated on the first start of shelf.
